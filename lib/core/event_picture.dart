import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'night_filter.dart';

class EventFrame {
  const EventFrame({
    required this.bgra,
    required this.width,
    required this.height,
    required this.stride,
    this.night,
    this.box,
  });

  final Uint8List bgra;
  final int width;
  final int height;
  final int stride;
  final NightTuning? night; // apply the night filter, as seen on screen
  final (double, double, double, double)? box; // normalised l, t, r, b of what moved
}

// Runs in a background isolate: mpv screenshots are taken before the GPU night
// shader, so the same filter is re-applied here for saved pictures.
Uint8List encodeEventPicture(EventFrame f) {
  final w = f.width, h = f.height;
  final out = img.Image(width: w, height: h, numChannels: 3);
  final rgb = f.night == null ? _plain(f) : _enhance(f, f.night!);
  final px = out.data!.buffer.asUint8List();
  px.setRange(0, rgb.length, rgb);

  final box = f.box;
  if (box != null) {
    final t = math.max(2, w ~/ 320);
    final x0 = (box.$1 * w).round().clamp(0, w - 1), y0 = (box.$2 * h).round().clamp(0, h - 1);
    final x1 = (box.$3 * w).round().clamp(0, w - 1), y1 = (box.$4 * h).round().clamp(0, h - 1);
    final pad = math.max(4, w ~/ 120);
    img.drawRect(
      out,
      x1: math.max(0, x0 - pad),
      y1: math.max(0, y0 - pad),
      x2: math.min(w - 1, x1 + pad),
      y2: math.min(h - 1, y1 + pad),
      color: img.ColorRgb8(255, 150, 30),
      thickness: t,
    );
  }
  return img.encodeJpg(out, quality: 90);
}

Uint8List _plain(EventFrame f) {
  final w = f.width, h = f.height;
  final rgb = Uint8List(w * h * 3);
  var o = 0;
  for (var y = 0; y < h; y++) {
    final row = y * f.stride;
    for (var x = 0; x < w; x++) {
      final i = row + x * 4;
      rgb[o++] = f.bgra[i + 2];
      rgb[o++] = f.bgra[i + 1];
      rgb[o++] = f.bgra[i];
    }
  }
  return rgb;
}

// Same steps as the GPU shader (night_shader.dart): edge-aware denoise, levels
// + curve, wide local contrast, capped fine sharpening.
Uint8List _enhance(EventFrame f, NightTuning t) {
  final w = f.width, h = f.height;
  final luma = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    final row = y * f.stride;
    for (var x = 0; x < w; x++) {
      final i = row + x * 4;
      luma[y * w + x] = (f.bgra[i + 2] * 0.299 + f.bgra[i + 1] * 0.587 + f.bgra[i] * 0.114) / 255;
    }
  }

  const lutSize = 1024;
  final pts = [(0.0, 0.0), ...t.curve, if (t.curve.last.$1 < 1.0) (1.0, 1.0)];
  final tone = Float32List(lutSize + 1);
  for (var k = 0; k <= lutSize; k++) {
    final x = ((k / lutSize - t.black) / (t.white - t.black)).clamp(0.0, 1.0);
    var v = pts.last.$2;
    for (var j = 1; j < pts.length; j++) {
      if (x <= pts[j].$1) {
        final (x0, y0) = pts[j - 1];
        final (x1, y1) = pts[j];
        v = y0 + (y1 - y0) * ((x - x0) / (x1 - x0));
        break;
      }
    }
    tone[k] = v;
  }
  double toneOf(double v) => tone[(v.clamp(0.0, 1.0) * lutSize).round()];

  final rangeW = Float32List(lutSize + 1); // exp(-d²·180) for |d| in 0..1
  for (var k = 0; k <= lutSize; k++) {
    final d = k / lutSize;
    rangeW[k] = math.exp(-d * d * 180);
  }
  const spatial = [0.4, 0.6, 0.4, 0.6, 1.0, 0.6, 0.4, 0.6, 0.4];
  final ring = <(int, int)>[
    for (var k = 0; k < 12; k++) ...[
      ((math.cos(k * math.pi / 6) * 6).round(), (math.sin(k * math.pi / 6) * 6).round()),
      ((math.cos(k * math.pi / 6) * 3).round(), (math.sin(k * math.pi / 6) * 3).round()),
    ],
  ];
  double at(int x, int y) => luma[y.clamp(0, h - 1) * w + x.clamp(0, w - 1)];

  final rgb = Uint8List(w * h * 3);
  var o = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final c = luma[y * w + x];
      var acc = 0.0, wsum = 0.0, box = 0.0, k = 0;
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final v = at(x + dx, y + dy);
          final wt = rangeW[((v - c).abs() * lutSize).round().clamp(0, lutSize)] * spatial[k++];
          acc += wt * v;
          wsum += wt;
          box += v;
        }
      }
      final yd = c + (acc / wsum - c) * t.denoise;
      box /= 9;
      var wide = 0.0;
      for (final (dx, dy) in ring) {
        wide += at(x + dx, y + dy);
      }
      wide = (wide + box * 6) / 30;

      final tc = toneOf(yd);
      final clar = tc + t.clarity * (tc - toneOf(wide));
      final sharp = (t.sharpen * (tc - toneOf(box))).clamp(-0.08, 0.08);
      final outY = (clar + sharp).clamp(0.0, 1.0);

      final i = y * f.stride + x * 4;
      final shift = yd - c;
      final r = toneOf(f.bgra[i + 2] / 255 + shift);
      final g = toneOf(f.bgra[i + 1] / 255 + shift);
      final b = toneOf(f.bgra[i] / 255 + shift);
      final delta = outY - (r * 0.299 + g * 0.587 + b * 0.114);
      rgb[o++] = ((r + delta).clamp(0.0, 1.0) * 255).round();
      rgb[o++] = ((g + delta).clamp(0.0, 1.0) * 255).round();
      rgb[o++] = ((b + delta).clamp(0.0, 1.0) * 255).round();
    }
  }
  return rgb;
}
