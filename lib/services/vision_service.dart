import 'dart:math' as math;

import 'package:flutter/services.dart';

typedef NormRect = (double, double, double, double); // left, top, right, bottom in 0..1

// Apple Vision's on-device person detector (VNDetectHumanRectanglesRequest,
// upper body), implemented natively in MainFlutterWindow.swift.
abstract final class VisionService {
  static const _channel = MethodChannel('home_cams/vision');

  // Looks around [near] (where motion was) rather than at the whole picture:
  // Vision shrinks its input, so a crop keeps small, far-away people large enough.
  static Future<List<NormRect>> findPeople(Uint8List bgra, int width, int height, int stride, NormRect near) async {
    final (l, t, r, b) = near;
    final cx = (l + r) / 2, cy = (t + b) / 2;
    final side = math.max(math.max(r - l, (b - t) * height / width) * 4, 0.22);
    final cl = (cx - side / 2).clamp(0.0, 1.0), cr = (cx + side / 2).clamp(0.0, 1.0);
    final hSide = side * width / height;
    final ct = (cy - hSide / 2).clamp(0.0, 1.0), cb = (cy + hSide / 2).clamp(0.0, 1.0);

    final x0 = (cl * width).floor(), x1 = (cr * width).ceil().clamp(x0 + 1, width);
    final y0 = (ct * height).floor(), y1 = (cb * height).ceil().clamp(y0 + 1, height);
    final cw = x1 - x0, ch = y1 - y0;
    final crop = Uint8List(cw * ch * 4);
    for (var y = 0; y < ch; y++) {
      final src = (y0 + y) * stride + x0 * 4;
      crop.setRange(y * cw * 4, (y + 1) * cw * 4, bgra, src);
    }

    final res = await _channel.invokeListMethod<Map<dynamic, dynamic>>('detectHumans', {
      'bgra': crop,
      'width': cw,
      'height': ch,
      'stride': cw * 4,
    });
    return [
      for (final m in res ?? const <Map<dynamic, dynamic>>[])
        if ((m['c'] as num? ?? 0) >= 0.3)
          (
            (x0 + (m['x'] as num) * cw) / width,
            (y0 + (m['y'] as num) * ch) / height,
            (x0 + ((m['x'] as num) + (m['w'] as num)) * cw) / width,
            (y0 + ((m['y'] as num) + (m['h'] as num)) * ch) / height,
          ),
    ];
  }
}
