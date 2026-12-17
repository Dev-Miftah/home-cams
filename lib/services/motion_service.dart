import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';

import '../core/camera_config.dart';
import '../core/event_picture.dart';
import '../core/motion_engine.dart';
import 'camera_stream.dart';
import 'motion_store.dart';
import 'motion_worker.dart';
import 'settings_store.dart';
import 'person_detector.dart';

class MotionEvent {
  const MotionEvent({required this.cameraId, required this.label, required this.time, this.path});
  final String cameraId;
  final String label; // Person | Motion | Sound
  final DateTime time;
  final String? path;

  bool get person => label == 'Person';
  bool get sound => label == 'Sound';
}

class MotionService {
  MotionService({
    required this.camera,
    required this.streamFor,
    required this.prefs,
    required this.onEvent,
    this.onFrame,
    MotionStore? store,
  }) : store = store ?? MotionStore();

  final CameraConfig Function(String id) camera;
  final CameraStream? Function(String id) streamFor;
  final AppPrefs Function() prefs;
  final void Function(MotionEvent event) onEvent;
  // Every analysed frame: what looked like moving objects (for the live preview).
  final void Function(String cameraId, List<NormRect> blobs)? onFrame;
  final MotionStore store;

  final _worker = MotionWorker();
  final _people = PersonDetector();
  final _watchers = <String, _Watcher>{};
  int _savesSinceCleanup = 0;
  Timer? _cleanupTimer;

  static const _frameEvery = Duration(milliseconds: 250); // 4 fps is plenty for people walking
  static const _saveGap = Duration(seconds: 5);

  void start() {
    _cleanupTimer ??= Timer.periodic(const Duration(hours: 1), (_) => cleanup());
    cleanup();
  }

  // Starts or stops per-camera watching to match the current settings.
  void sync(List<CameraConfig> cameras) {
    final wanted = {
      for (final c in cameras)
        if (c.motion.enabled) c.id,
    };
    for (final id in _watchers.keys.toList()) {
      if (!wanted.contains(id)) {
        _watchers.remove(id)!.stopped = true;
        _worker.forget(id);
      }
    }
    for (final id in wanted) {
      if (_watchers.containsKey(id)) continue;
      final w = _watchers[id] = _Watcher();
      _run(id, w);
    }
  }

  Future<int> cleanup() async {
    final p = prefs();
    try {
      return await store.cleanup(keepDays: p.motionKeepDays, maxBytes: p.motionMaxMb * 1024 * 1024);
    } catch (e) {
      debugPrint('motion cleanup failed: $e');
      return 0;
    }
  }

  void dispose() {
    for (final w in _watchers.values) {
      w.stopped = true;
    }
    _watchers.clear();
    _cleanupTimer?.cancel();
    _worker.dispose();
    _people.dispose();
  }

  // A picture of this moment for an event the picture didn't show (a sound).
  Future<String?> savePicture(String id, String label) async {
    final stream = streamFor(id);
    if (stream == null || !stream.isLive) return null;
    final width = stream.player.state.width, height = stream.player.state.height;
    if (width == null || height == null || width <= 0 || height <= 0) return null;
    try {
      final raw = await stream.player.screenshot(format: null);
      if (raw == null || raw.length < width * height * 4) return null;
      final cfg = camera(id);
      final frame = EventFrame(
        bgra: raw,
        width: width,
        height: height,
        stride: raw.length ~/ height,
        night: stream.nightActive ? cfg.nightPreset.tuning : null,
      );
      final jpeg = await Isolate.run(() => encodeEventPicture(frame));
      final path = await store.save(cfg.name, label, DateTime.now(), jpeg);
      if (++_savesSinceCleanup >= 20) {
        _savesSinceCleanup = 0;
        unawaited(cleanup());
      }
      return path;
    } catch (e) {
      debugPrint('[$id] saving $label picture failed: $e');
      return null;
    }
  }

  Future<void> _run(String id, _Watcher w) async {
    await _worker.start();
    while (!w.stopped) {
      await Future<void>.delayed(_frameEvery);
      if (w.stopped) break;
      final stream = streamFor(id);
      if (stream == null || !stream.isLive) continue;
      final width = stream.player.state.width, height = stream.player.state.height;
      if (width == null || height == null || width <= 0 || height <= 0) continue;

      Uint8List? raw;
      try {
        raw = await stream.player.screenshot(format: null);
      } catch (_) {
        continue;
      }
      if (raw == null || raw.length < width * height * 4) continue;
      final stride = raw.length ~/ height;
      final cfg = camera(id);
      final result = await _worker.process(
        camera: id,
        bgra: raw,
        width: width,
        height: height,
        stride: stride,
        zones: cfg.motion.zones,
        sensitivity: cfg.motion.sensitivity,
        time: DateTime.now().millisecondsSinceEpoch / 1000,
      );
      if (w.stopped) break;
      onFrame?.call(id, result.blobs);
      if (result.hits.isEmpty || DateTime.now().isBefore(w.nextSave)) continue;
      await _handle(cfg, stream, result.hits.first, raw, width, height, stride, w);
    }
  }

  Future<void> _handle(
    CameraConfig cfg,
    CameraStream stream,
    MotionHit hit,
    Uint8List raw,
    int width,
    int height,
    int stride,
    _Watcher w,
  ) async {
    NormRect box = (hit.left, hit.top, hit.right, hit.bottom);
    var people = const <NormRect>[];
    try {
      people = await _people.findPeople(raw, width, height, stride, box);
    } catch (e) {
      debugPrint('[${cfg.name}] person check failed: $e');
    }
    if (cfg.motion.onlyPeople && people.isEmpty) {
      // Avoid re-running the person check on every frame of the same rustling bush.
      w.nextSave = DateTime.now().add(const Duration(seconds: 1));
      return;
    }
    if (people.isNotEmpty) box = people.first;

    final now = DateTime.now();
    w.nextSave = now.add(_saveGap);
    final label = people.isNotEmpty ? 'Person' : 'Motion';
    if (!prefs().motionSavePictures) {
      onEvent(MotionEvent(cameraId: cfg.id, label: label, time: now));
      return;
    }
    final frame = EventFrame(
      bgra: raw,
      width: width,
      height: height,
      stride: stride,
      night: stream.nightActive ? cfg.nightPreset.tuning : null,
      box: box,
    );
    String? path;
    try {
      final jpeg = await Isolate.run(() => encodeEventPicture(frame));
      path = await store.save(cfg.name, label, now, jpeg);
    } catch (e) {
      debugPrint('[${cfg.name}] saving motion picture failed: $e');
    }
    onEvent(MotionEvent(cameraId: cfg.id, label: label, time: now, path: path));
    if (++_savesSinceCleanup >= 20) {
      _savesSinceCleanup = 0;
      unawaited(cleanup());
    }
  }
}

class _Watcher {
  bool stopped = false;
  DateTime nextSave = DateTime.fromMillisecondsSinceEpoch(0);
}
