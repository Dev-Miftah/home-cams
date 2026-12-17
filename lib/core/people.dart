import 'dart:math' as math;
import 'dart:typed_data';

typedef NormRect = (double, double, double, double); // left, top, right, bottom in 0..1
typedef PixelRect = (int, int, int, int); // x0, y0, x1, y1 (exclusive)

// Person detectors shrink their input, so they look at a square around [near]
// (where motion was) rather than the whole picture: small, far-away people stay
// large enough. At least 22% of the frame's width.
PixelRect cropAround(NormRect near, int width, int height) {
  final (l, t, r, b) = near;
  final cx = (l + r) / 2, cy = (t + b) / 2;
  final side = math.max(math.max(r - l, (b - t) * height / width) * 4, 0.22);
  final cl = (cx - side / 2).clamp(0.0, 1.0), cr = (cx + side / 2).clamp(0.0, 1.0);
  final hSide = side * width / height;
  final ct = (cy - hSide / 2).clamp(0.0, 1.0), cb = (cy + hSide / 2).clamp(0.0, 1.0);
  final x0 = (cl * width).floor(), x1 = (cr * width).ceil().clamp(x0 + 1, width);
  final y0 = (ct * height).floor(), y1 = (cb * height).ceil().clamp(y0 + 1, height);
  return (x0, y0, x1, y1);
}

Uint8List cropBgra(Uint8List bgra, int stride, PixelRect crop) {
  final (x0, y0, x1, y1) = crop;
  final cw = x1 - x0, ch = y1 - y0;
  final out = Uint8List(cw * ch * 4);
  for (var y = 0; y < ch; y++) {
    final src = (y0 + y) * stride + x0 * 4;
    out.setRange(y * cw * 4, (y + 1) * cw * 4, bgra, src);
  }
  return out;
}

// A box found inside the crop (0..1 of the crop) back in the whole frame.
NormRect fromCrop(NormRect box, PixelRect crop, int width, int height) {
  final (x0, y0, x1, y1) = crop;
  final cw = x1 - x0, ch = y1 - y0;
  final (l, t, r, b) = box;
  return ((x0 + l * cw) / width, (y0 + t * ch) / height, (x0 + r * cw) / width, (y0 + b * ch) / height);
}

// ── Bundled model (EfficientDet-Lite0, COCO) ──

abstract final class PersonModel {
  static const asset = 'assets/models/efficientdet_lite0.tflite';
  static const size = 320; // input: 320×320 RGB, uint8
  static const personClass = 0;
  static const minScore = 0.3;

  // The crop of a BGRA frame as the model's input, stretched to size × size
  // (crops are about square), sampled bilinearly.
  static Uint8List input(Uint8List bgra, int stride, PixelRect crop) {
    final (x0, y0, x1, y1) = crop;
    final cw = x1 - x0, ch = y1 - y0;
    final out = Uint8List(size * size * 3);
    final sx = cw / size, sy = ch / size;
    var o = 0;
    for (var y = 0; y < size; y++) {
      final double fy = ((y + 0.5) * sy - 0.5).clamp(0.0, ch - 1.0);
      final int iy = fy.floor();
      final wy = fy - iy;
      final iy1 = math.min(iy + 1, ch - 1);
      final row0 = (y0 + iy) * stride, row1 = (y0 + iy1) * stride;
      for (var x = 0; x < size; x++) {
        final double fx = ((x + 0.5) * sx - 0.5).clamp(0.0, cw - 1.0);
        final int ix = fx.floor();
        final wx = fx - ix;
        final ix1 = math.min(ix + 1, cw - 1);
        final p0 = (x0 + ix) * 4, p1 = (x0 + ix1) * 4;
        for (final c in const [2, 1, 0]) {
          final top = bgra[row0 + p0 + c] * (1 - wx) + bgra[row0 + p1 + c] * wx;
          final bottom = bgra[row1 + p0 + c] * (1 - wx) + bgra[row1 + p1 + c] * wx;
          out[o++] = (top * (1 - wy) + bottom * wy).round();
        }
      }
    }
    return out;
  }

  // The model's detection outputs (boxes as top, left, bottom, right in 0..1),
  // best first, people only.
  static List<NormRect> people({
    required Float32List boxes,
    required Float32List classes,
    required Float32List scores,
    required int count,
  }) {
    final found = <(double, NormRect)>[];
    for (var i = 0; i < math.min(count, scores.length); i++) {
      if (classes[i].round() != personClass || scores[i] < minScore) continue;
      final t = boxes[i * 4].clamp(0.0, 1.0), l = boxes[i * 4 + 1].clamp(0.0, 1.0);
      final b = boxes[i * 4 + 2].clamp(0.0, 1.0), r = boxes[i * 4 + 3].clamp(0.0, 1.0);
      if (r <= l || b <= t) continue;
      found.add((scores[i], (l, t, r, b)));
    }
    found.sort((a, b) => b.$1.compareTo(a.$1));
    return [for (final f in found) f.$2];
  }
}
