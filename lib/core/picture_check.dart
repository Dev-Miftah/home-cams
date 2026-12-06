import 'dart:math' as math;
import 'dart:typed_data';

// When H.265/H.264 data arrives damaged, the decoder stands in for the missing
// reference frames with mid-grey (Y = 128) and keeps "playing" a flat grey
// picture with blocky smears. Time still moves, so the freeze watchdog can't
// tell. Real scenes, even foggy or dark ones, are never mostly one exact grey.
abstract final class PictureCheck {
  static const _grey = 128;
  static const _tolerance = 6;
  static const brokenShare = 0.6;

  // Share of sampled pixels that are the decoder's stand-in grey (0..1).
  static double greyShare(Uint8List bgra, {int samples = 4000}) {
    final pixels = bgra.length ~/ 4;
    if (pixels == 0) return 0;
    final step = math.max(1, pixels ~/ samples);
    var grey = 0, count = 0;
    for (var i = 0; i < pixels; i += step) {
      final o = i * 4;
      if ((bgra[o] - _grey).abs() <= _tolerance &&
          (bgra[o + 1] - _grey).abs() <= _tolerance &&
          (bgra[o + 2] - _grey).abs() <= _tolerance) {
        grey++;
      }
      count++;
    }
    return grey / count;
  }

  // A raw frame (before the night shader) that is mostly the stand-in grey.
  static bool isBroken(Uint8List bgra) => greyShare(bgra) >= brokenShare;
}
