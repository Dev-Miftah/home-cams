import 'dart:async';

import '../core/camera_config.dart';
import '../core/sound_detector.dart';
import 'camera_audio.dart';
import 'camera_stream.dart';

// Listens for loud sounds on every camera that has sound detection on.
//
// Over the local network a separate audio-only connection is used (the camera's
// audio timestamps don't match its video), and only while the grid stream plays:
// that proves the address and login work, so it never adds failed logins.
// Through EZVIZ cloud the grid stream's own sound is used (see
// CameraStream.setSoundTap): no second cloud stream, no extra data.
class SoundService {
  SoundService({required this.cameras, required this.gridStream, required this.onSound, this.onChanged});

  final List<CameraConfig> Function() cameras;
  final CameraStream? Function(String id) gridStream;
  final void Function(String cameraId, double peakDb) onSound;
  final void Function()? onChanged; // a camera started or stopped being listened to

  final _listeners = <String, _Listener>{}; // LAN: audio-only connections
  final _taps = <String, _Tap>{}; // cloud: the grid stream's own sound
  final _listening = <String>{};
  Timer? _timer;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) => sync());
    sync();
  }

  bool listening(String id) => _listening.contains(id);

  // Starts or stops listening to match the cameras' settings and connections.
  void sync() {
    final lan = <String, CameraConfig>{};
    final cloud = <String, (CameraConfig, CameraStream)>{};
    for (final c in cameras()) {
      final grid = gridStream(c.id);
      if (!c.sound.enabled || c.stopped || grid == null) continue;
      if (grid.source == StreamSource.lan && grid.isLive) lan[c.id] = c;
      if (grid.source == StreamSource.cloud) cloud[c.id] = (c, grid);
    }

    for (final id in _listeners.keys.toList()) {
      final want = lan[id];
      if (want == null || want.streamUrl(hd: false) != _listeners[id]!.audio.url) {
        unawaited(_listeners.remove(id)!.audio.dispose());
      }
    }
    for (final c in lan.values) {
      final existing = _listeners[c.id];
      if (existing != null) {
        existing.detector.sensitivity = c.sound.sensitivity;
        continue;
      }
      final detector = _detector(c);
      final audio = CameraAudio(
        name: c.name,
        url: c.streamUrl(hd: false),
        output: AudioOutput.levels,
        onLevel: detector.level,
      );
      _listeners[c.id] = _Listener(audio, detector);
      unawaited(audio.start());
    }

    for (final id in _taps.keys.toList()) {
      final want = cloud[id];
      final tap = _taps[id]!;
      if (want == null || !identical(want.$2, tap.stream)) {
        _taps.remove(id);
        unawaited(tap.stream.setSoundTap(null));
      }
    }
    for (final (c, grid) in cloud.values) {
      final existing = _taps[c.id];
      if (existing != null) {
        existing.detector.detector.sensitivity = c.sound.sensitivity;
        continue;
      }
      final detector = _detector(c);
      _taps[c.id] = _Tap(grid, detector);
      unawaited(grid.setSoundTap(detector.level));
    }

    final now = {
      ..._listeners.keys,
      for (final e in _taps.entries)
        if (e.value.stream.isLive) e.key,
    };
    if (now.length != _listening.length || !_listening.containsAll(now)) {
      _listening
        ..clear()
        ..addAll(now);
      onChanged?.call();
    }
  }

  _Detection _detector(CameraConfig c) {
    final detector = SoundDetector(sensitivity: c.sound.sensitivity);
    final clock = Stopwatch()..start();
    return _Detection(detector, (db) {
      final peak = detector.add(db, clock.elapsedMilliseconds / 1000);
      if (peak != null) onSound(c.id, peak);
    });
  }

  Future<void> dispose() async {
    _timer?.cancel();
    for (final l in _listeners.values) {
      await l.audio.dispose();
    }
    _listeners.clear();
    for (final t in _taps.values) {
      await t.stream.setSoundTap(null);
    }
    _taps.clear();
  }
}

class _Detection {
  _Detection(this.detector, this.level);
  final SoundDetector detector;
  final void Function(double db) level;
}

class _Listener {
  _Listener(this.audio, this.detection);
  final CameraAudio audio;
  final _Detection detection;
  SoundDetector get detector => detection.detector;
}

class _Tap {
  _Tap(this.stream, this.detector);
  final CameraStream stream;
  final _Detection detector;
}
