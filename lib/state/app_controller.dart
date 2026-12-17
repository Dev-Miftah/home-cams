import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

import '../core/camera_config.dart';
import '../core/ir_detector.dart';
import '../core/motion.dart';
import '../services/camera_audio.dart';
import '../services/camera_finder.dart';
import '../services/camera_stream.dart';
import '../services/ezviz_cloud.dart';
import '../services/sound_service.dart';
import '../services/motion_service.dart';
import '../services/motion_store.dart';
import '../services/platform.dart';
import '../services/settings_store.dart';
import '../core/people.dart';

class AppController extends ChangeNotifier {
  AppController(this._store, [this._motionStore]);

  final SettingsStore _store;
  final MotionStore? _motionStore;

  List<CameraConfig> _cameras = const [];
  List<CameraConfig> get cameras => _cameras;

  AppPrefs _prefs = const AppPrefs();
  AppPrefs get prefs => _prefs;

  EzvizCloud _cloud = EzvizCloud(appKey: '', appSecret: '');

  bool canPlay(CameraConfig c) => c.canPlay(cloudReady: _prefs.cloudReady);

  final _grid = <String, CameraStream>{};
  final _ir = <String, IrSignal>{};
  // HD streams kept running for "high detail" motion watching; the full view reuses them.
  final _detectHd = <String, CameraStream>{};
  bool _focusShared = false;

  late final MotionService _motion = MotionService(
    camera: camera,
    // High detail uses the HD stream when it plays; otherwise (e.g. the cloud
    // refuses a second stream) the grid stream keeps detection going.
    streamFor: (id) {
      final hd = _detectHd[id];
      return (hd != null && hd.isLive) ? hd : _grid[id];
    },
    prefs: () => _prefs,
    onEvent: _onMotion,
    onFrame: _onMotionFrame,
    store: _motionStore,
  );

  late final SoundService _sound = SoundService(
    cameras: () => _cameras,
    gridStream: (id) => _grid[id],
    onSound: _onSound,
    onChanged: () => _disposed ? null : notifyListeners(),
  );
  bool soundListening(String id) => _sound.listening(id);

  Future<void> _onSound(String id, double peakDb) async {
    if (_disposed || !_cameras.any((c) => c.id == id)) return;
    final cfg = camera(id);
    final now = DateTime.now();
    final path = cfg.sound.savePictures && _prefs.motionSavePictures ? await _motion.savePicture(id, 'Sound') : null;
    if (_disposed) return;
    debugPrint('[${cfg.name}] sound detected (${peakDb.toStringAsFixed(0)} dBFS)');
    _onMotion(MotionEvent(cameraId: id, label: 'Sound', time: now, path: path));
  }

  // ── Sound in full view (muted every time a camera opens) ──

  CameraAudio? _speaker;
  bool _soundOn = false;
  bool get soundOn => _soundOn;

  Future<void> toggleSound() => setSound(!_soundOn);

  Future<void> setSound(bool on) async {
    final id = _focusedId;
    if (id == null) return;
    _soundOn = on && canPlay(camera(id));
    final old = _speaker;
    _speaker = null;
    await old?.dispose();
    await _focusStream?.setMuted(true);
    if (_soundOn) {
      final cfg = camera(id);
      final grid = _grid[id];
      if (grid?.source == StreamSource.cloud && _focusStream != null) {
        // The cloud's HLS audio plays fine in the video player itself.
        await _focusStream!.setLevel(cfg.volume);
        await _focusStream!.setMuted(false);
      } else {
        _speaker = CameraAudio(
          name: cfg.name,
          url: cfg.streamUrl(hd: false),
          output: AudioOutput.speaker,
          initialVolume: cfg.volume,
        );
        unawaited(_speaker!.start());
      }
    }
    notifyListeners();
  }

  // While dragging the slider: change what you hear. On release: remember it.
  Future<void> previewVolume(int volume) async {
    await _speaker?.setVolume(volume);
    await _focusStream?.setLevel(volume);
  }

  Future<void> saveVolume(String id, int volume) => updateCamera(camera(id).copyWith(volume: volume.clamp(0, 100)));
  MotionStore get motionStore => _motion.store;
  final _events = <String, ValueNotifier<MotionEvent?>>{};
  // Bumps on every saved motion picture so the events screen can refresh.
  final eventsVersion = ValueNotifier<int>(0);

  bool _editingZones = false;
  bool get editingZones => _editingZones;

  // Live "what the detector sees" boxes for the camera whose zones are being edited.
  final motionPreview = ValueNotifier<List<NormRect>>(const []);

  String? _focusedId;
  String? get focusedId => _focusedId;
  CameraConfig? get focused => _focusedId == null ? null : camera(_focusedId!);

  CameraStream? _focusStream;
  CameraStream? get focusStream => _focusStream;

  bool _scanning = false;
  bool get scanning => _scanning;

  // Separate notifier: progress ticks hundreds of times per search and only the
  // progress widgets need it, not the whole tree (or the native menu bar).
  final scanProgress = ValueNotifier<double>(0);

  FindReport? _lastReport;
  FindReport? get lastReport => _lastReport;

  bool _showStats = false;
  bool get showStats => _showStats;

  DateTime? _lastAutoLocate;
  final _refusedLogins = <String, DateTime>{}; // see CameraFinder.loginKey

  // Cameras whose HD stream kept dropping (weak Wi-Fi, too many HD viewers): their
  // grid shows the small stream for a day, or until the setting changes. The saved
  // setting is left alone; the pause is remembered across restarts.
  static const hdPauseFor = Duration(hours: 24);
  final _hdEnds = <String, List<DateTime>>{};
  DateTime? hdPausedUntil(String id) {
    final ms = _prefs.hdPausedUntil[id];
    if (ms == null) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(ms);
    return until.isAfter(DateTime.now()) ? until : null;
  }

  bool hdPaused(String id) => hdPausedUntil(id) != null;
  bool gridHd(CameraConfig c) => c.hdInGrid && !hdPaused(c.id);

  Future<void> _setHdPause(String id, DateTime? until) async {
    final map = Map<String, int>.from(_prefs.hdPausedUntil)
      ..removeWhere((_, ms) => ms < DateTime.now().millisecondsSinceEpoch);
    until == null ? map.remove(id) : map[id] = until.millisecondsSinceEpoch;
    _prefs = _prefs.copyWith(hdPausedUntil: map);
    await _store.savePrefs(_prefs);
  }

  bool _disposed = false;
  final _badgeTimers = <Timer>{};

  // ── Setup ──

  Future<void> init() async {
    _cameras = await _store.loadCameras();
    _prefs = await _store.loadPrefs();
    _cloud = _cloudFrom(_prefs);
    for (final c in _cameras) {
      _startGrid(c);
    }
    _syncDetectStreams();
    _motion
      ..start()
      ..sync(_cameras);
    _sound.start();
    await _applyPrefs();
    notifyListeners();
    if (_cameras.any((c) => c.locatable && c.host.isEmpty)) unawaited(_autoLocate());
  }

  void _startGrid(CameraConfig c) {
    final stream = CameraStream(
      c,
      hd: gridHd(c),
      ir: _irFor(c.id),
      detectIr: true,
      onUnreachable: () {
        if (_cameras.any((x) => x.id == c.id && x.locatable)) unawaited(_autoLocate());
      },
      onLanDropped: () => _onGridDropped(c.id),
      cloud: () => _cloud,
    );
    _grid[c.id] = stream;
    stream.start();
  }

  // Two drops of the playing HD grid stream within 3 minutes: show the small stream.
  void _onGridDropped(String id) {
    if (_disposed || !_cameras.any((c) => c.id == id)) return;
    final cam = camera(id);
    if (!gridHd(cam)) return;
    final now = DateTime.now();
    final ends = (_hdEnds[id] ??= [])
      ..add(now)
      ..removeWhere((t) => now.difference(t) > const Duration(minutes: 3));
    if (ends.length < 2) return;
    debugPrint('[${cam.name}] HD stream keeps getting cut; the grid shows the small stream');
    _hdEnds.remove(id);
    unawaited(_setHdPause(id, now.add(hdPauseFor)));
    final old = _grid[id];
    if (old != null) _retire(old);
    _startGrid(cam);
    _syncDetectStreams();
    if (_focusedId == id && _focusStream == null) {
      _focusedId = null;
      openFocus(id);
    }
    notifyListeners();
  }

  IrSignal _irFor(String id) => _ir.putIfAbsent(id, IrSignal.new);

  CameraConfig camera(String id) => _cameras.firstWhere((c) => c.id == id);
  CameraStream gridStream(String id) => _grid[id]!;

  // ── Focus (one camera fills the window) ──

  // The grid's low-res stream keeps playing underneath, so switching back is instant.
  CameraStream displayStreamFor(String id) => (_focusedId == id && _focusStream != null) ? _focusStream! : _grid[id]!;

  void openFocus(String id) {
    if (_focusedId == id) return;
    unawaited(setSound(false));
    _disposeFocusStream();
    _focusedId = id;
    final c = camera(id);
    if (canPlay(c) && !gridHd(c)) {
      final shared = _detectHd[id];
      _focusShared = shared != null;
      _focusStream =
          shared ?? (CameraStream(c, hd: true, ir: _irFor(id), withAudio: true, cloud: () => _cloud)..start());
    }
    notifyListeners();
  }

  void closeFocus() {
    if (_focusedId == null) return;
    unawaited(setSound(false));
    _disposeFocusStream();
    _focusedId = null;
    _editingZones = false;
    _cameraPanel = false;
    notifyListeners();
  }

  // The settings panel beside the picture in full view; it follows ← / → to the next camera.
  bool _cameraPanel = false;
  bool get cameraPanel => _cameraPanel;
  void toggleCameraPanel() {
    if (_focusedId == null) return;
    _cameraPanel = !_cameraPanel;
    notifyListeners();
  }

  void focusStep(int delta) {
    if (_focusedId == null || _cameras.length < 2) return;
    final i = _cameras.indexWhere((c) => c.id == _focusedId);
    _editingZones = false;
    openFocus(_cameras[(i + delta) % _cameras.length].id);
  }

  void _disposeFocusStream() {
    final s = _focusStream;
    _focusStream = null;
    if (s != null) {
      // A shared HD stream keeps watching for motion; just silence it again.
      _focusShared ? s.setMuted(true) : _retire(s);
    }
    _focusShared = false;
  }

  void _syncDetectStreams() {
    for (final c in _cameras) {
      final want = c.motion.enabled && c.motion.highDetail && canPlay(c) && !c.hdInGrid && !hdPaused(c.id);
      final have = _detectHd[c.id];
      if (want && have == null) {
        _detectHd[c.id] = CameraStream(c, hd: true, ir: _irFor(c.id), withAudio: true, cloud: () => _cloud)..start();
      } else if (!want && have != null) {
        _detectHd.remove(c.id);
        // The full view is still showing it: hand ownership over instead.
        identical(_focusStream, have) ? _focusShared = false : _retire(have);
      }
    }
  }

  // Widgets fading out still hold the stream for a moment; release it after
  // the transition so they never touch a disposed player.
  void _retire(CameraStream stream) {
    _retiring.add(stream);
    Timer(const Duration(milliseconds: 600), () {
      if (_retiring.remove(stream)) stream.dispose();
    });
  }

  final _retiring = <CameraStream>{};

  void toggleStats() {
    _showStats = !_showStats;
    notifyListeners();
  }

  // ── Motion ──

  ValueListenable<MotionEvent?> eventFor(String id) => _events.putIfAbsent(id, () => ValueNotifier(null));

  void _onMotion(MotionEvent e) {
    // A detection can still be finishing while the app shuts down.
    if (_disposed) return;
    final n = _events.putIfAbsent(e.cameraId, () => ValueNotifier(null));
    n.value = e;
    eventsVersion.value++;
    late final Timer timer;
    timer = Timer(const Duration(seconds: 10), () {
      _badgeTimers.remove(timer);
      if (!_disposed && identical(n.value, e)) n.value = null;
    });
    _badgeTimers.add(timer);
  }

  void _onMotionFrame(String id, List<NormRect> blobs) {
    if (!_disposed && _editingZones && _focusedId == id) motionPreview.value = blobs;
  }

  void toggleZoneEditing() {
    if (_focusedId == null) return;
    _editingZones = !_editingZones;
    motionPreview.value = const [];
    notifyListeners();
  }

  // Stopping closes every connection to the camera (video, motion, sound) until started again.
  Future<void> setStopped(String id, bool stopped) async {
    if (stopped && _focusedId == id) await setSound(false);
    await updateCamera(camera(id).copyWith(stopped: stopped));
  }

  Future<void> updateMotion(String id, MotionSettings motion) => updateCamera(camera(id).copyWith(motion: motion));

  Future<int> cleanupMotionPictures() => _motion.cleanup();

  // ── Adding, removing, ordering cameras ──

  Future<void> addCamera(CameraConfig c) async {
    _cameras = [..._cameras, c];
    await _store.saveCameras(_cameras);
    _startGrid(c);
    _syncDetectStreams();
    _motion.sync(_cameras);
    _sound.sync();
    notifyListeners();
    if (c.locatable && c.host.isEmpty) unawaited(findCameras());
  }

  Future<void> removeCamera(String id) async {
    if (_focusedId == id) closeFocus();
    _cameras = [
      for (final c in _cameras)
        if (c.id != id) c,
    ];
    await _store.saveCameras(_cameras);
    final grid = _grid.remove(id);
    if (grid != null) _retire(grid);
    final hd = _detectHd.remove(id);
    if (hd != null) _retire(hd);
    _motion.sync(_cameras);
    _sound.sync();
    notifyListeners();
  }

  Future<void> moveCamera(String id, int delta) => moveCameraTo(id, _cameras.indexWhere((c) => c.id == id) + delta);

  // Dragging a tile onto another tile's place.
  Future<void> moveCameraTo(String id, int target) async {
    final i = _cameras.indexWhere((c) => c.id == id);
    final j = target.clamp(0, _cameras.length - 1);
    if (i < 0 || i == j) return;
    final list = [..._cameras];
    list.insert(j, list.removeAt(i));
    _cameras = list;
    await _store.saveCameras(_cameras);
    notifyListeners();
  }

  String nextCameraName() {
    final taken = {for (final c in _cameras) c.name};
    var n = _cameras.length + 1;
    while (taken.contains('Camera $n')) {
      n++;
    }
    return 'Camera $n';
  }

  // ── Camera settings ──

  Future<void> updateCamera(CameraConfig next) async {
    final prev = camera(next.id);
    final needsSearch = next.locatable && next.host.isEmpty && prev.code != next.code;
    _cameras = [for (final c in _cameras) c.id == next.id ? next : c];
    await _store.saveCameras(_cameras);

    final grid = _grid[next.id]!;
    if (prev.hdInGrid != next.hdInGrid) {
      if (hdPaused(next.id)) await _setHdPause(next.id, null);
      _hdEnds.remove(next.id);
      _retire(grid);
      _startGrid(next);
    } else {
      await grid.updateConfig(next);
    }

    await _detectHd[next.id]?.updateConfig(next);
    _syncDetectStreams();
    _motion.sync(_cameras);
    _sound.sync();

    if (_focusedId == next.id) {
      if (prev.hdInGrid != next.hdInGrid || (!canPlay(prev) && canPlay(next))) {
        _focusedId = null;
        openFocus(next.id);
      } else if (!_focusShared) {
        await _focusStream?.updateConfig(next);
      }
    }
    notifyListeners();
    // A code was just added for a camera with no address yet: go find it.
    if (needsSearch) unawaited(findCameras());
  }

  Future<void> cycleNightMode([String? id]) async {
    final targets = id != null ? [camera(id)] : _cameras;
    if (targets.isEmpty) return;
    final mode = targets.first.nightMode.next;
    for (final c in targets) {
      await updateCamera(c.copyWith(nightMode: mode));
    }
  }

  Future<void> retry([String? id]) async {
    if (id != null) {
      await _grid[id]?.retry();
      await _detectHd[id]?.retry();
      if (_focusedId == id && !_focusShared) await _focusStream?.retry();
      return;
    }
    for (final s in [..._grid.values, ..._detectHd.values]) {
      await s.retry();
    }
    if (!_focusShared) await _focusStream?.retry();
  }

  // ── Finding cameras on the network ──

  // [auto]: a background search. A search the user asks for also retries codes
  // that were refused before (the camera may have been briefly locked).
  Future<FindReport?> findCameras({bool auto = false}) async {
    if (_scanning) return null;
    if (!auto) _refusedLogins.clear();
    _scanning = true;
    scanProgress.value = 0;
    notifyListeners();
    try {
      final report = await CameraFinder.locate(
        _cameras,
        playing: {
          for (final e in _grid.entries)
            if (e.value.isLive && e.value.source == StreamSource.lan) e.key,
        },
        refused: _refusedLogins,
        onProgress: (p) {
          if (!_disposed) scanProgress.value = p;
        },
      );
      if (_disposed) return report;
      for (final e in report.matched.entries) {
        final c = camera(e.key);
        final serial = c.serial.isEmpty ? report.serials[c.id] : null;
        if (c.host != e.value || c.port != 554 || serial != null) {
          await updateCamera(c.copyWith(host: e.value, port: 554, serial: serial));
        }
      }
      _lastReport = report;
      return report;
    } finally {
      _scanning = false;
      if (!_disposed) notifyListeners();
    }
  }

  // Cameras get new addresses from the router now and then; re-find them quietly.
  Future<void> _autoLocate() async {
    final now = DateTime.now();
    if (_scanning || (_lastAutoLocate != null && now.difference(_lastAutoLocate!) < const Duration(minutes: 5))) {
      return;
    }
    _lastAutoLocate = now;
    await findCameras(auto: true);
  }

  // ── App preferences ──

  Future<void> updatePrefs(AppPrefs next) async {
    final cloudChanged =
        next.cloudAppKey != _prefs.cloudAppKey ||
        next.cloudAppSecret != _prefs.cloudAppSecret ||
        next.cloudHost != _prefs.cloudHost;
    final storageChanged = next.motionKeepDays != _prefs.motionKeepDays || next.motionMaxMb != _prefs.motionMaxMb;
    _prefs = next;
    await _store.savePrefs(next);
    await _applyPrefs();
    if (cloudChanged) {
      _cloud = _cloudFrom(next);
      _syncDetectStreams();
      // Cameras that were waiting for a way in can start through the cloud now.
      for (final s in {..._grid.values, ..._detectHd.values, ?_focusStream}) {
        if (!s.isLive) await s.retry();
      }
    }
    if (storageChanged) unawaited(_motion.cleanup());
    notifyListeners();
  }

  // Checks keys before saving them: logs in and lists the account's cameras.
  Future<List<CloudDevice>> testCloud(AppPrefs draft) => _cloudFrom(draft).devices();

  static EzvizCloud _cloudFrom(AppPrefs p) =>
      EzvizCloud(appKey: p.cloudAppKey, appSecret: p.cloudAppSecret, host: p.cloudHost);

  Future<void> toggleAlwaysOnTop() => updatePrefs(_prefs.copyWith(alwaysOnTop: !_prefs.alwaysOnTop));

  Future<void> _applyPrefs() async {
    await WakelockPlus.toggle(enable: _prefs.keepAwake);
    if (PlatformInfo.hasWindow) await windowManager.setAlwaysOnTop(_prefs.alwaysOnTop);
  }

  // ── Phones: nothing plays while the app is in the background ──

  bool _paused = false;
  bool get paused => _paused;

  Future<void> pause() async {
    if (_paused || _disposed) return;
    _paused = true;
    await setSound(false);
    await Future.wait([
      for (final s in {..._grid.values, ..._detectHd.values, ?_focusStream}) s.setPaused(true),
    ]);
    _sound.sync();
    notifyListeners();
  }

  Future<void> resume() async {
    if (!_paused || _disposed) return;
    _paused = false;
    await Future.wait([
      for (final s in {..._grid.values, ..._detectHd.values, ?_focusStream}) s.setPaused(false),
    ]);
    _sound.sync();
    notifyListeners();
  }

  // Called before the app quits. Flutter doesn't dispose anything on exit, and a
  // player still running when the Dart VM shuts down crashes mpv (its core
  // thread calls back into an isolate that no longer exists).
  Future<void> shutdown() async {
    if (_disposed) return;
    _disposed = true;
    _motion.dispose();
    final streams = {..._grid.values, ..._detectHd.values, ?_focusStream, ..._retiring};
    _retiring.clear();
    final closing = <Future<void>>[_sound.dispose(), ?_speaker?.dispose()];
    for (final s in streams) {
      s.dispose();
      closing.add(s.closed);
    }
    await Future.wait(closing).timeout(const Duration(seconds: 3), onTimeout: () => const []);
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_sound.dispose());
    unawaited(_speaker?.dispose());
    for (final t in _badgeTimers) {
      t.cancel();
    }
    _motion.dispose();
    if (!_focusShared) _focusStream?.dispose();
    for (final s in [..._grid.values, ..._detectHd.values]) {
      s.dispose();
    }
    for (final n in _events.values) {
      n.dispose();
    }
    eventsVersion.dispose();
    motionPreview.dispose();
    for (final n in _ir.values) {
      n.dispose();
    }
    scanProgress.dispose();
    super.dispose();
  }
}
