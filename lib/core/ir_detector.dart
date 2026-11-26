import 'dart:math' as math;

import 'package:flutter/foundation.dart';

abstract final class IrDetector {
  // IR night view is pure greyscale, so mean chroma spread sits near 0;
  // daylight colour footage is typically 10+. Compression noise stays below 4.
  static const threshold = 4.0;

  static double colorfulness(Uint8List bgra, {int samples = 4000}) {
    final pixels = bgra.length ~/ 4;
    if (pixels == 0) return 0;
    final step = math.max(1, pixels ~/ samples);
    var total = 0;
    var count = 0;
    for (var i = 0; i < pixels; i += step) {
      final o = i * 4;
      final b = bgra[o], g = bgra[o + 1], r = bgra[o + 2];
      total += (r - g).abs() + (g - b).abs();
      count++;
    }
    return total / count;
  }

  static bool isIr(Uint8List bgra) => colorfulness(bgra) < threshold;
}

// Shared per camera: the grid stream reports, every stream of that camera listens.
class IrSignal extends ValueNotifier<bool> {
  IrSignal() : super(false);

  bool _primed = false;
  bool? _pending;
  int _streak = 0;

  // First reading applies at once; later flips need two agreeing readings so a
  // passing headlight or a brief colour glitch doesn't toggle the filter.
  void report(bool ir) {
    if (!_primed) {
      _primed = true;
      value = ir;
      return;
    }
    if (ir == value) {
      _pending = null;
      _streak = 0;
      return;
    }
    _streak = _pending == ir ? _streak + 1 : 1;
    _pending = ir;
    if (_streak >= 2) {
      _pending = null;
      _streak = 0;
      value = ir;
    }
  }
}
