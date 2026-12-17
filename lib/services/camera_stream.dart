import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../core/camera_config.dart';
import '../core/ir_detector.dart';
import '../core/night_filter.dart';
import '../core/night_shader.dart';
import '../core/picture_check.dart';
import 'ezviz_cloud.dart';
import 'pcm_pipe.dart';
import 'rtsp_probe.dart';

enum StreamStatus { idle, connecting, live, reconnecting, failed }

enum StreamSource {
  none(''),
  lan('LAN'),
  cloud('Cloud');

  const StreamSource(this.label);
  final String label;
}

class StreamStats {
  const StreamStats({this.width, this.height, this.fps, this.bitrateKbps, this.decoder});
  final int? width;
  final int? height;
  final double? fps;
  final double? bitrateKbps;
  final String? decoder;
}

class CameraStream extends ChangeNotifier {
  CameraStream(
    this._config, {
    required this.hd,
    required this.ir,
    this.detectIr = false,
    this.withAudio = false,
    this.onUnreachable,
    this.onLanDropped,
    EzvizCloud? Function()? cloud,
  }) : _cloud = cloud ?? _noCloud {
    // Created up front: Player.open waits for an attached controller, so the
    // video output is always ready before the first frame arrives.
    controller = VideoController(player, configuration: VideoControllerConfiguration(hwdec: _hwdec));
    // VideoController finishes setting up in a post-frame callback; make sure a
    // frame comes even if nothing else is redrawing, or open() would wait forever.
    SchedulerBinding.instance.scheduleFrame();
  }

  final bool hd;
  final IrSignal ir;
  final bool detectIr;
  final bool withAudio;
  final VoidCallback? onUnreachable;
  final VoidCallback? onLanDropped; // a playing direct (LAN) stream froze, ended or failed
  final EzvizCloud? Function() _cloud;

  static EzvizCloud? _noCloud() => null;

  // Apple: software decoding, since in media_kit's mpv build VideoToolbox fails the
  // first frames of every session (VT -12909, green frames) before mpv falls back
  // anyway. Android: software too, because a MediaCodec call that never returns
  // holds mpv's core lock, and media_kit's synchronous property calls then freeze
  // the Dart thread for good. Windows: the hardware decoder, copied back to memory
  // so mpv's screenshot-raw (motion, night detection) keeps working.
  static final _hwdec = Platform.isWindows ? 'auto-copy' : 'no';

  final Player player = Player(
    configuration: const PlayerConfiguration(
      title: 'Home Cams',
      bufferSize: 4 * 1024 * 1024,
      logLevel: MPVLogLevel.warn,
      protocolWhitelist: ['rtsp', 'rtsps', 'rtp', 'srtp', 'udp', 'tcp', 'tls', 'http', 'https', 'data', 'crypto'],
    ),
  );

  late final VideoController controller;

  CameraConfig _config;
  CameraConfig get config => _config;

  StreamStatus _status = StreamStatus.idle;
  StreamStatus get status => _status;
  bool get isLive => _status == StreamStatus.live;

  String? _message;
  String? get message => _message;

  int _attempt = 0;
  int get attempt => _attempt;

  bool _muted = true;
  bool get muted => _muted;

  String _appliedShader = '';
  bool get nightActive => _appliedShader.isNotEmpty;

  StreamSource _source = StreamSource.none;
  StreamSource get source => _source;

  bool _configured = false;
  bool _started = false;
  bool _disposed = false;
  bool _irBusy = false;
  bool _healthBusy = false;
  int _brokenFrames = 0;
  DateTime? _lastDamage; // the decoder last reported damaged or missing data
  static final _damage = RegExp(
    r'Could not find ref|Error while decoding|error while decoding MB|concealing|cu_qp_delta|'
    r'PPS id out of range|Error parsing NAL|CABAC',
  );
  int _irTick = 0;
  int _irFastLeft = 0;
  DateTime _liveSince = DateTime.now();
  bool _retryPending = false;
  bool _lanCheckBusy = false;
  int _ticks = 0;
  int _generation = 0;
  Duration? _lastPosition;
  DateTime _lastProgress = DateTime.now();
  DateTime _connectStartedAt = DateTime.now();
  Timer? _watchdog;
  Timer? _irTimer;
  Timer? _healthTimer;
  Timer? _retryTimer;
  Timer? _errorCheck;
  final _subs = <StreamSubscription<dynamic>>[];

  static const _stallTimeout = Duration(seconds: 8);
  // Cloud video comes as HLS in ~4 s chunks, so give it more slack.
  static const _cloudStallTimeout = Duration(seconds: 15);
  static const _connectTimeout = Duration(seconds: 15);
  // The cloud has to wake the camera and set up a relay first.
  static const _cloudConnectTimeout = Duration(seconds: 25);
  // While on cloud, look for the camera on this Wi-Fi every 30 ticks (60 s).
  @visibleForTesting
  static int lanRecheckTicks = 30;
  static const _lanKnock = Duration(milliseconds: 1200);
  // Quick readings right after going live so the filter settles within
  // seconds, then a slow cadence (every 10th tick = 20 s) to catch dusk/dawn.
  // The first frames of a fresh stream are skipped; they can be half-decoded.
  static const _irTickEvery = Duration(seconds: 2);
  static const _irFastChecks = 4;
  static const _irSlowEvery = 10;
  static const _irSettle = Duration(milliseconds: 1500);

  NativePlayer get _native => player.platform as NativePlayer;

  bool get _cloudReady => _cloud()?.configured ?? false;

  // ── Lifecycle ──

  Future<void> start() async {
    if (_started || _disposed) return;
    _started = true;
    ir.addListener(_applyFilter);
    _subs
      ..add(player.stream.position.listen(_onPosition))
      ..add(player.stream.error.listen(_onError))
      ..add(player.stream.width.listen((_) => notifyListeners()))
      ..add(player.stream.log.listen(_onLog))
      ..add(
        player.stream.completed.listen((done) {
          if (done) _scheduleReconnect('Stream ended');
        }),
      );
    _watchdog = Timer.periodic(const Duration(seconds: 2), (_) => _tick());
    if (detectIr) _irTimer = Timer.periodic(_irTickEvery, (_) => _irTickHandler());
    _healthTimer = Timer.periodic(const Duration(seconds: 5), (_) => _checkPicture());
    await _open();
  }

  Future<void> retry() async {
    _attempt = 0;
    await _open();
  }

  Future<void> updateConfig(CameraConfig next) async {
    final restart = !next.sameStreamAs(_config);
    _config = next;
    if (restart) {
      _attempt = 0;
      await _open();
    } else {
      await _applyFilter();
      notifyListeners();
    }
  }

  // While a phone app is in the background: no connection, no decoding.
  bool _paused = false;
  Future<void> setPaused(bool paused) async {
    if (_paused == paused || _disposed) return;
    _paused = paused;
    _attempt = 0;
    await _open();
  }

  Future<void> setMuted(bool muted) async {
    if (!withAudio) return;
    _muted = muted;
    await player.setVolume(muted ? 0 : _level.toDouble());
    notifyListeners();
  }

  int _level = 100;
  Future<void> setLevel(int level) async {
    _level = level.clamp(0, 100);
    if (withAudio && !_muted) await player.setVolume(_level.toDouble());
  }

  Future<StreamStats> stats() async {
    Future<String?> prop(String name) async {
      try {
        final v = await _native.getProperty(name);
        return v.isEmpty ? null : v;
      } catch (_) {
        return null;
      }
    }

    final fps = await prop('estimated-vf-fps');
    final bitrate = await prop('video-bitrate');
    return StreamStats(
      width: player.state.width,
      height: player.state.height,
      fps: double.tryParse(fps ?? ''),
      bitrateKbps: (double.tryParse(bitrate ?? '') ?? 0) / 1000,
      decoder: await prop('hwdec-current'),
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _watchdog?.cancel();
    _errorCheck?.cancel();
    _irTimer?.cancel();
    _healthTimer?.cancel();
    _retryTimer?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    ir.removeListener(_applyFilter);
    _closed = Future.wait([player.dispose(), if (_tapPipe != null) _tapPipe!.close()]);
    super.dispose();
  }

  // Completes once the player is gone and mpv no longer calls back into Dart.
  Future<void> get closed => _closed ?? Future.value();
  Future<void>? _closed;

  // ── Connection ──

  Future<void> _open() async {
    if (_disposed) return;
    final generation = ++_generation;
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryPending = false;
    _errorCheck?.cancel();
    _errorCheck = null;

    if (_paused || !_config.canPlay(cloudReady: _cloudReady)) {
      _setSource(StreamSource.none);
      await player.stop();
      _set(StreamStatus.idle, _paused ? 'Paused' : (_config.stopped ? 'Stopped' : 'Not set up yet'));
      return;
    }

    await _configureOnce();
    _lastPosition = null;
    _connectStartedAt = DateTime.now();
    _set(_attempt == 0 ? StreamStatus.connecting : StreamStatus.reconnecting, _attempt == 0 ? null : _message);
    await _applyFilter();

    final String url;
    try {
      url = await _pickSource();
    } on CloudException catch (e) {
      if (_disposed || generation != _generation) return;
      _attempt++;
      _retryIn(e.fatal ? const Duration(seconds: 60) : _backoff(_attempt), e.message, failed: e.fatal);
      return;
    }
    // A manual retry or config change started another attempt meanwhile.
    if (_disposed || generation != _generation) return;
    await _tuneForSource();
    _connectStartedAt = DateTime.now();
    await player.open(Media(url), play: true);
  }

  // On this Wi-Fi → direct RTSP (fast, no limits). Otherwise → EZVIZ cloud.
  Future<String> _pickSource() async {
    final useCloud = _config.canUseCloud(cloudReady: _cloudReady);
    // Never found on this Wi-Fi yet: it may be here now.
    if (!_config.hasLocal) onUnreachable?.call();
    if (_config.hasLocal) {
      final onLan = !useCloud || await RtspProbe.isPortOpen(_config.lanHost, _config.lanPort, timeout: _lanKnock);
      if (onLan) {
        _setSource(StreamSource.lan);
        return _config.streamUrl(hd: hd);
      }
      // Not at its last address: the router may have given it a new one.
      onUnreachable?.call();
    }
    _setSource(StreamSource.cloud);
    return _cloud()!.liveUrl(_config.serial, hd: hd, code: _config.code);
  }

  // LAN: no buffering for the lowest delay. Cloud HLS: a few seconds of
  // in-memory buffer so chunk boundaries don't stutter (never on disk).
  Future<void> _tuneForSource() async {
    final cloud = _source == StreamSource.cloud;
    // Over the local network EZVIZ audio carries timestamps hours away from the
    // video, so this player never starts it; full-view sound uses an audio-only
    // connection instead (CameraAudio) and this one skips decoding audio.
    if (withAudio) {
      await _native.setProperty('aid', cloud ? 'auto' : 'no');
    } else {
      await _applySoundTap(cloud);
    }
    await _native.setProperty('cache', cloud ? 'yes' : 'no');
    await _native.setProperty('cache-secs', cloud ? '8' : '1');
  }

  void _retryIn(Duration delay, String message, {bool failed = false}) {
    _retryPending = true;
    _set(failed ? StreamStatus.failed : StreamStatus.reconnecting, message);
    _retryTimer?.cancel();
    _retryTimer = Timer(delay, _open);
  }

  // Back home (or the camera came back to this Wi-Fi): leave the cloud.
  Future<void> _maybeReturnToLan() async {
    if (!_config.hasLocal) {
      // No local address yet: let the app look for the camera on this network.
      onUnreachable?.call();
      return;
    }
    if (_lanCheckBusy) return;
    _lanCheckBusy = true;
    try {
      final generation = _generation;
      final onLan = await RtspProbe.isPortOpen(_config.lanHost, _config.lanPort, timeout: _lanKnock);
      if (onLan && !_disposed && generation == _generation && _source == StreamSource.cloud) {
        debugPrint('[${_config.name}${hd ? ' HD' : ''}] camera is on this Wi-Fi again, switching to LAN');
        _attempt = 0;
        await _open();
      }
    } finally {
      _lanCheckBusy = false;
    }
  }

  void _setSource(StreamSource source) {
    if (_source == source) return;
    _source = source;
    notifyListeners();
  }

  Future<void> _configureOnce() async {
    if (_configured) return;
    _configured = true;
    final props = <String, String>{
      'rtsp-transport': 'tcp',
      'cache': 'no',
      // Live view runs for hours; never spool the stream to disk.
      'cache-on-disk': 'no',
      'cache-pause': 'no',
      'demuxer-max-back-bytes': '0',
      'demuxer-lavf-analyzeduration': '1',
      'demuxer-lavf-o':
          'fflags=+nobuffer+discardcorrupt,'
          'protocol_whitelist=[${player.platform!.configuration.protocolWhitelist.join(',')}]',
      'network-timeout': '8',
      if (!withAudio) 'aid': 'no',
    };
    for (final e in props.entries) {
      await _native.setProperty(e.key, e.value);
    }
    if (withAudio) await player.setVolume(0);
  }

  void _onPosition(Duration position) {
    if (position == _lastPosition) return;
    _lastPosition = position;
    _lastProgress = DateTime.now();
    if (_status != StreamStatus.live && position > Duration.zero) {
      _attempt = 0;
      _irFastLeft = _irFastChecks;
      _liveSince = DateTime.now();
      _set(StreamStatus.live, null);
    }
  }

  void _onLog(PlayerLog log) {
    // EZVIZ cloud HEVC carries private NAL units the decoder skips, ~20 per second.
    if (log.text.contains('Invalid NAL unit')) return;
    if (_damage.hasMatch(log.text)) _lastDamage = DateTime.now();
    debugPrint('[${_config.name}${hd ? ' HD' : ''}] mpv ${log.level}: ${log.prefix}: ${log.text.trim()}');
  }

  void _onError(String error) {
    debugPrint('[${_config.name}${hd ? ' HD' : ''}] $error');
    if (_status == StreamStatus.failed) return;
    // media_kit seeks to the current position after every Android surface change
    // (a tile scrolling into view, rotation). A live stream can't seek; nothing broke.
    if (error.startsWith('Cannot seek') || error.contains('force-seekable')) return;
    // EZVIZ's HLS servers close the connection between chunks every minute or
    // two; mpv reports an error, then fetches the next chunk on a new connection
    // without a gap. Restarting there would only blank the picture, so restart
    // only if the video really stopped.
    if (_status == StreamStatus.live && _source == StreamSource.cloud) {
      _errorCheck ??= Timer(const Duration(milliseconds: 2500), () {
        _errorCheck = null;
        if (_status != StreamStatus.live) return;
        if (DateTime.now().difference(_lastProgress) > const Duration(seconds: 1)) {
          _scheduleReconnect('Connection lost');
        }
      });
      return;
    }
    _scheduleReconnect('Connection lost');
  }

  void _tick() {
    if (_disposed || _retryPending) return;
    _ticks++;
    final now = DateTime.now();
    final connectTimeout = _source == StreamSource.cloud ? _cloudConnectTimeout : _connectTimeout;
    switch (_status) {
      case StreamStatus.live
          when now.difference(_lastProgress) > (_source == StreamSource.cloud ? _cloudStallTimeout : _stallTimeout):
        _scheduleReconnect('Video froze');
      case StreamStatus.connecting || StreamStatus.reconnecting when now.difference(_connectStartedAt) > connectTimeout:
        _scheduleReconnect('No video from camera');
      case StreamStatus.live when _source == StreamSource.cloud && _ticks % lanRecheckTicks == 0:
        _maybeReturnToLan();
      default:
        break;
    }
  }

  Future<void> _scheduleReconnect(String reason) async {
    if (_disposed || _retryPending || _status == StreamStatus.failed) return;
    if (_paused || !_config.canPlay(cloudReady: _cloudReady)) return;
    _retryPending = true;
    final generation = _generation;
    // A direct stream that was playing a moment ago: the address and login are
    // fine, so reconnect at once without a test login (which costs seconds and
    // one more session on a camera that is already struggling).
    final droppedWhileLive = _status == StreamStatus.live && _source == StreamSource.lan;
    _attempt++;
    var delay = droppedWhileLive ? const Duration(milliseconds: 300) : _backoff(_attempt);
    _set(StreamStatus.reconnecting, reason);
    if (droppedWhileLive) onLanDropped?.call();

    if (_source == StreamSource.cloud) {
      // EZVIZ ends relayed streams after a few minutes; the same link usually
      // works again at once. If it keeps failing, ask for a fresh one.
      if (_attempt >= 2) _cloud()?.forget(_config.serial, hd: hd);
    } else if (!droppedWhileLive && (_attempt <= 2 || _attempt % 4 == 0)) {
      // Diagnose early: repeated logins with a wrong code can lock the camera out.
      final result = await RtspProbe.check(_config, hd: hd);
      // A manual retry or config change already reopened the stream.
      if (_disposed || generation != _generation) return;
      switch (result) {
        case ProbeStatus.wrongCode || ProbeStatus.pathNotFound:
          _retryPending = false;
          await player.stop();
          _set(StreamStatus.failed, result.messageFor(_config.brand));
          return;
        case ProbeStatus.rtspOff:
          delay = const Duration(seconds: 30);
          _set(StreamStatus.reconnecting, result.message);
        case ProbeStatus.unreachable:
          _set(StreamStatus.reconnecting, result.message);
          onUnreachable?.call();
          // Not on this Wi-Fi: hop over to the cloud right away if we can.
          if (_config.canUseCloud(cloudReady: _cloudReady)) delay = const Duration(seconds: 1);
        case ProbeStatus.ok || ProbeStatus.error:
          break;
      }
    }

    if (_disposed || generation != _generation) return;
    _retryTimer = Timer(delay, _open);
  }

  static Duration _backoff(int attempt) => Duration(seconds: const [1, 2, 4, 8, 15][(attempt - 1).clamp(0, 4)]);

  // ── Sound detection on the cloud ──
  //
  // The cloud's HLS stream carries sound with matching timestamps, so the tile's
  // own (silent) player can send it to the app: no second cloud stream. Over the
  // local network the camera's timestamps are off and SoundService uses a
  // separate audio-only connection instead.

  void Function(double db)? _soundTap;
  PcmPipe? _tapPipe;

  Future<void> setSoundTap(void Function(double db)? onLevel) async {
    final wasOn = _soundTap != null;
    _soundTap = onLevel;
    if ((onLevel != null) == wasOn) return;
    // Sound output is chosen when the stream opens: restart a cloud stream in use.
    if (_source == StreamSource.cloud && _status != StreamStatus.idle && _status != StreamStatus.failed) {
      await retry();
    }
    if (onLevel == null) {
      final pipe = _tapPipe;
      _tapPipe = null;
      await pipe?.close();
    }
  }

  Future<void> _applySoundTap(bool cloud) async {
    final tap = _soundTap;
    if (cloud && tap != null) {
      _tapPipe ??= await PcmPipe.create('hc_tap_${identityHashCode(this)}', (db) => _soundTap?.call(db));
    }
    final pipe = _tapPipe;
    if (cloud && tap != null && pipe != null) {
      for (final e in pipe.playerProperties.entries) {
        await _native.setProperty(e.key, e.value);
      }
      await _native.setProperty('aid', 'auto');
    } else {
      // Never decode sound without a pipe to send it to.
      await _native.setProperty('aid', 'no');
    }
  }

  // ── Night filter ──

  Future<void> _applyFilter() async {
    if (_disposed) return;
    final active = switch (_config.nightMode) {
      NightMode.on => true,
      NightMode.off => false,
      NightMode.auto => ir.value,
    };
    final shader = active ? await NightShader.pathFor(_config.nightPreset) : '';
    if (_disposed || shader == _appliedShader) return;
    _appliedShader = shader;
    await _native.setProperty('glsl-shaders', shader);
    notifyListeners();
  }

  void _irTickHandler() {
    _irTick++;
    if (_status != StreamStatus.live || DateTime.now().difference(_liveSince) < _irSettle) return;
    if (_irFastLeft > 0) {
      _irFastLeft--;
      _checkIr();
    } else if (_irTick % _irSlowEvery == 0) {
      _checkIr();
    }
  }

  Future<void> _checkIr() async {
    if (_disposed || _irBusy || _status != StreamStatus.live) return;
    _irBusy = true;
    try {
      final frame = await player.screenshot(format: null);
      if (frame != null && frame.isNotEmpty) ir.report(IrDetector.isIr(frame));
    } catch (e) {
      debugPrint('[${_config.name}] IR check failed: $e');
    } finally {
      _irBusy = false;
    }
  }

  // Damaged camera data can leave the decoder showing flat grey while time keeps
  // moving (see PictureCheck). Two grey looks in a row: start the stream afresh.
  Future<void> _checkPicture() async {
    if (_disposed || _healthBusy || _status != StreamStatus.live) return;
    if (DateTime.now().difference(_liveSince) < const Duration(seconds: 3)) return;
    _healthBusy = true;
    try {
      final frame = await player.screenshot(format: null);
      if (_disposed || _status != StreamStatus.live || frame == null || frame.isEmpty) return;
      // Only after the decoder reported damage: a plain grey wall is never "broken".
      final damage = _lastDamage;
      final damaged = damage != null && DateTime.now().difference(damage) < const Duration(seconds: 30);
      _brokenFrames = damaged && PictureCheck.isBroken(frame) ? _brokenFrames + 1 : 0;
      if (_brokenFrames >= 2) {
        _brokenFrames = 0;
        debugPrint('[${_config.name}${hd ? ' HD' : ''}] picture turned to grey, reconnecting');
        _scheduleReconnect('Picture lost');
      }
    } catch (e) {
      debugPrint('[${_config.name}] picture check failed: $e');
    } finally {
      _healthBusy = false;
    }
  }

  void _set(StreamStatus status, String? message) {
    if (_disposed) return;
    if (_status == status && _message == message) return;
    if (_status != status) {
      debugPrint(
        '[${_config.name}${hd ? ' HD' : ''}] ${status.name}${message == null ? '' : ': $message'} (${_source.label})',
      );
    }
    _status = status;
    _message = message;
    notifyListeners();
  }
}
