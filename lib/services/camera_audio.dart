import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import 'pcm_pipe.dart';

// An audio-only connection to a camera, separate from its video.
//
// EZVIZ cameras stamp their audio with times hours away from their video, so a
// player that keeps sound and picture in step never starts the sound (or drops
// most of it). Asking for the audio alone sidesteps that: it costs ~16 KB/s and
// plays at once. In [levels] mode the decoded sound goes through a pipe to the
// app as 8 kHz mono samples, turned into one loudness value per 100 ms; nothing
// is ever written to disk.
enum AudioOutput { speaker, levels }

class CameraAudio {
  CameraAudio({required this.name, required this.url, required this.output, int initialVolume = 80, this.onLevel})
    : _volume = initialVolume;

  final String name;
  final String url; // the camera's RTSP address, login included
  final AudioOutput output;
  final void Function(double db)? onLevel;

  Player? _player;
  PcmPipe? _pipe;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _retry;
  bool _disposed = false;
  int _volume;

  Future<void> start() async {
    if (_disposed) return;
    final player = _player = Player(
      configuration: const PlayerConfiguration(
        title: 'Home Cams audio',
        bufferSize: 512 * 1024,
        logLevel: MPVLogLevel.warn,
        protocolWhitelist: ['rtsp', 'rtsps', 'rtp', 'srtp', 'udp', 'tcp', 'tls', 'data', 'crypto'],
      ),
    );
    final native = player.platform as NativePlayer;
    final props = <String, String>{
      'vid': 'no',
      'rtsp-transport': 'tcp',
      'cache': 'no',
      'cache-on-disk': 'no',
      'demuxer-max-back-bytes': '0',
      'initial-audio-sync': 'no',
      'demuxer-lavf-o':
          'fflags=+nobuffer,allowed_media_types=audio,'
          'protocol_whitelist=[${player.platform!.configuration.protocolWhitelist.join(',')}]',
    };
    if (output == AudioOutput.levels) {
      final pipe = _pipe = await PcmPipe.create(
        '${Directory.systemTemp.path}/hc_audio_${identityHashCode(this)}.pcm',
        (db) => onLevel?.call(db),
      );
      if (pipe == null || _disposed) {
        debugPrint('[$name] sound: could not create the audio pipe');
        await player.dispose();
        return;
      }
      props
        ..addAll(pipe.playerProperties)
        ..['untimed'] = 'yes';
    }
    for (final e in props.entries) {
      await native.setProperty(e.key, e.value);
    }
    _subs
      ..add(player.stream.completed.listen((done) => done ? _reconnectSoon() : null))
      ..add(player.stream.error.listen((_) => _reconnectSoon()));
    if (output == AudioOutput.speaker) await player.setVolume(_volume.toDouble());
    await player.open(Media(url), play: true);
  }

  Future<void> setVolume(int volume) async {
    _volume = volume.clamp(0, 100);
    await _player?.setVolume(_volume.toDouble());
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _retry?.cancel();
    for (final s in _subs) {
      await s.cancel();
    }
    await _player?.dispose();
    await _pipe?.close();
  }

  void _reconnectSoon() {
    if (_disposed || (_retry?.isActive ?? false)) return;
    _retry = Timer(const Duration(seconds: 5), () async {
      if (_disposed) return;
      await _player?.open(Media(url), play: true);
    });
  }
}
