import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cams/core/picture_check.dart';

// BGRA frame, 320 × 180, every pixel from [pixel].
Uint8List _frame(int Function(int x, int y) pixel, {int w = 320, int h = 180}) {
  final f = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = pixel(x, y).clamp(0, 255);
      final o = (y * w + x) * 4;
      f[o] = v;
      f[o + 1] = v;
      f[o + 2] = v;
      f[o + 3] = 255;
    }
  }
  return f;
}

void main() {
  final rnd = math.Random(7);

  test('the decoder stand-in grey is broken', () {
    expect(PictureCheck.isBroken(_frame((_, _) => 128)), isTrue);
  });

  test('grey with blocky smears over a third of it is still broken', () {
    final f = _frame((x, y) => (x ~/ 16 + y ~/ 16) % 3 == 0 ? 60 + rnd.nextInt(120) : 128);
    expect(PictureCheck.greyShare(f), greaterThan(0.6));
    expect(PictureCheck.isBroken(f), isTrue);
  });

  test('a black frame, a dark scene or a night picture is not broken', () {
    expect(PictureCheck.isBroken(_frame((_, _) => 0)), isFalse, reason: 'lens covered or privacy mode');
    expect(PictureCheck.isBroken(_frame((_, _) => 20 + rnd.nextInt(30))), isFalse, reason: 'dark scene');
    expect(PictureCheck.isBroken(_frame((x, y) => (x * 255 ~/ 320 + rnd.nextInt(20)))), isFalse, reason: 'IR gradient');
  });

  test('an ordinary noisy picture is not broken', () {
    expect(PictureCheck.isBroken(_frame((_, _) => rnd.nextInt(256))), isFalse);
  });
}
