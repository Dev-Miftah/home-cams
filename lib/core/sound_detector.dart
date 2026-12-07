import 'dart:math' as math;
import 'dart:typed_data';

import 'sound.dart';

// Loudness of a block of 16-bit little-endian mono samples, in dBFS (0 = loudest).
double blockLevel(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  final n = pcm.length ~/ 2;
  if (n == 0) return -100;
  var sum = 0.0;
  for (var i = 0; i < n; i++) {
    final v = data.getInt16(i * 2, Endian.little) / 32768.0;
    sum += v * v;
  }
  return math.max(-100, 10 * math.log(math.max(sum / n, 1e-10)) / math.ln10);
}

// Finds sounds that stand out from a camera's usual background noise.
//
// Fed one loudness value per ~100 ms block. The background follows quiet blocks
// (down quickly, up slowly), so wind, rain or traffic become the new normal; a
// sound triggers when it rises a sensitivity-dependent margin above it for a
// moment. A new noise that stays loud for ~9 s is accepted as the background at
// once instead of triggering forever. The background never counts as quieter
// than [floor]: gaps in the audio (a dropped cloud chunk, a restart) would
// otherwise drag it down to silence and make ordinary noise look loud.
class SoundDetector {
  SoundDetector({this.sensitivity = SoundSensitivity.medium});

  SoundSensitivity sensitivity;

  static const warmup = 3.0; // seconds of listening before anything can trigger
  static const minLoud = 2; // blocks in a row (~200 ms)
  static const cooldown = 10.0; // seconds between detections
  static const floor = -60.0; // dBFS: the background is never taken as quieter than this
  static const acceptAfter = 90; // loud blocks in a row (~9 s, under the cooldown) before it becomes background

  double? _background;
  double _start = -1;
  double _quietUntil = 0;
  int _loud = 0;
  double _peak = -100;

  double? get background => _background;

  // Returns the peak level (dBFS) when a sound is detected, otherwise null.
  double? add(double db, double t) {
    if (_start < 0) _start = t;
    final bg = math.max(_background ?? db, floor);
    final loud = db >= bg + sensitivity.margin;
    if (loud) {
      _loud++;
      _peak = math.max(_peak, db);
    } else {
      _loud = 0;
      _peak = -100;
    }
    if (_loud > acceptAfter) {
      // Loud for ~9 s without a break: that's the new normal (a generator, heavy rain).
      _background = db;
      _loud = 0;
      _peak = -100;
      return null;
    }
    if (!loud) {
      final rate = db < bg ? 0.1 : 0.02;
      _background = math.max(floor, _background == null ? db : bg + (db - bg) * rate);
    }
    if (t - _start < warmup || _loud < minLoud || t < _quietUntil) return null;
    _quietUntil = t + cooldown;
    return _peak;
  }
}
