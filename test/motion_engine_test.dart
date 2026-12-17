import 'dart:math' as math;
import 'dart:typed_data';

import 'package:home_cams/core/motion.dart';
import 'package:home_cams/core/motion_engine.dart';
import 'package:flutter_test/flutter_test.dart';

// Synthetic night-ish scene: grey background with sensor noise, plus bright
// square "objects" (a head is ~4-6 px at the engine's working size).
GrayFrame _scene(math.Random rnd, {List<(int, int, int)> objects = const [], int bg = 70, int noise = 6}) {
  const w = 192, h = 108;
  final d = Uint8List(w * h);
  for (var i = 0; i < d.length; i++) {
    d[i] = (bg + rnd.nextInt(noise * 2 + 1) - noise).clamp(0, 255);
  }
  for (final (ox, oy, size) in objects) {
    for (var y = oy; y < oy + size && y < h; y++) {
      for (var x = ox; x < ox + size && x < w; x++) {
        if (x >= 0 && y >= 0) d[y * w + x] = 190;
      }
    }
  }
  return GrayFrame(d, w, h);
}

const _strip = MotionZone(id: 'road', kind: ZoneKind.crossing, left: 0.0, top: 0.05, right: 1.0, bottom: 0.25);
const _gate = MotionZone(id: 'gate', kind: ZoneKind.area, left: 0.1, top: 0.3, right: 0.5, bottom: 0.8);

void main() {
  late math.Random rnd;
  late MotionEngine engine;
  var t = 0.0;
  var step = 0.25; // 4 frames per second, like the app

  List<MotionHit> feed(GrayFrame f, List<MotionZone> zones, [MotionSensitivity s = MotionSensitivity.medium]) {
    t += step;
    return engine.process(f, zones, s, t);
  }

  setUp(() {
    rnd = math.Random(7);
    engine = MotionEngine();
    t = 0;
    step = 0.25;
  });

  test('a still, noisy night scene never triggers', () {
    final hits = <MotionHit>[];
    for (var i = 0; i < 120; i++) {
      hits.addAll(feed(_scene(rnd), [_strip, _gate], MotionSensitivity.high));
    }
    expect(hits, isEmpty);
  });

  test('someone stepping into an area zone triggers within half a second', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_gate]);
    }
    final hits = <MotionHit>[];
    for (var i = 0; i < 4; i++) {
      hits.addAll(feed(_scene(rnd, objects: [(40 + i * 3, 50, 8)]), [_gate]));
    }
    expect(hits.map((h) => h.zoneId), contains('gate'));
    final h = hits.first;
    expect(h.left, greaterThan(0.15));
    expect(h.right, lessThan(0.5));
  });

  test('a small head walking along the road crosses the strip', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_strip]);
    }
    final hits = <MotionHit>[];
    // 5 px head moving left → right across the top strip in ~3 s.
    for (var x = 5; x < 185; x += 15) {
      hits.addAll(feed(_scene(rnd, objects: [(x, 12, 5)]), [_strip]));
    }
    expect(hits.where((h) => h.kind == ZoneKind.crossing), isNotEmpty);
  });

  test('leaves swaying in place do not count as crossing', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_strip]);
    }
    final hits = <MotionHit>[];
    for (var i = 0; i < 60; i++) {
      final sway = (math.sin(i * 0.9) * 6).round();
      hits.addAll(feed(_scene(rnd, objects: [(90 + sway, 10, 7), (130 - sway, 14, 6)]), [_strip]));
    }
    expect(hits, isEmpty);
  });

  test('car headlights lighting up the whole picture are ignored', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_strip, _gate]);
    }
    final hits = <MotionHit>[];
    for (var i = 0; i < 3; i++) {
      hits.addAll(feed(_scene(rnd, bg: 150), [_strip, _gate]));
    }
    for (var i = 0; i < 6; i++) {
      hits.addAll(feed(_scene(rnd), [_strip, _gate]));
    }
    expect(hits, isEmpty);
  });

  test('isolated single-pixel flicker is filtered out', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_gate]);
    }
    final hits = <MotionHit>[];
    for (var i = 0; i < 30; i++) {
      final f = _scene(rnd);
      for (var k = 0; k < 6; k++) {
        final x = 20 + rnd.nextInt(76), y = 32 + rnd.nextInt(54);
        if ((x + y).isEven) f.data[y * f.width + x] = 255; // scattered, never touching
      }
      hits.addAll(feed(f, [_gate], MotionSensitivity.high));
    }
    expect(hits, isEmpty);
  });

  test('movement outside every zone is ignored; no zones means the whole picture', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_gate]);
    }
    final outside = <MotionHit>[];
    for (var i = 0; i < 6; i++) {
      outside.addAll(feed(_scene(rnd, objects: [(150 + i * 2, 80, 10)]), [_gate]));
    }
    expect(outside, isEmpty);

    engine = MotionEngine();
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), const []);
    }
    final whole = <MotionHit>[];
    for (var i = 0; i < 6; i++) {
      whole.addAll(feed(_scene(rnd, objects: [(150 + i * 2, 80, 10)]), const []));
    }
    expect(whole.map((h) => h.zoneId), contains(MotionEngine.allZone.id));
  });

  // Sunlit leaves in wind: random pixels across a big part of the strip jump
  // brighter/darker every frame (what produced false pictures on a real outdoor camera).
  GrayFrame leafy(List<(int, int, int)> objects) {
    final f = _scene(rnd, objects: objects);
    for (var y = 6; y < 27; y++) {
      for (var x = 20; x < 180; x++) {
        if (rnd.nextDouble() < 0.15) {
          f.data[y * f.width + x] = (f.data[y * f.width + x] + (rnd.nextBool() ? 45 : -45)).clamp(0, 255);
        }
      }
    }
    for (final (ox, oy, size) in objects) {
      for (var y = oy; y < oy + size; y++) {
        for (var x = ox; x < ox + size; x++) {
          f.data[y * f.width + x] = 190;
        }
      }
    }
    return f;
  }

  test('leaves flickering all over the strip never count as a crossing (10 scenes)', () {
    final hits = <MotionHit>[];
    for (var seed = 1; seed <= 10; seed++) {
      rnd = math.Random(seed * 101);
      engine = MotionEngine();
      for (var i = 0; i < 160; i++) {
        hits.addAll(feed(leafy(const []), [_strip]));
      }
    }
    expect(hits, isEmpty);
  });

  test('constantly moving leaves stop triggering an area zone once learned', () {
    const bush = MotionZone(id: 'bush', kind: ZoneKind.area, left: 0.1, top: 0.05, right: 0.95, bottom: 0.25);
    final late = <MotionHit>[];
    for (var i = 0; i < 120; i++) {
      final hits = feed(leafy(const []), [bush]);
      if (i >= 60) late.addAll(hits);
    }
    expect(late, isEmpty, reason: 'after ~15 s the bush is part of the background');
  });

  test('a person walking past behind moving leaves is still detected', () {
    for (var i = 0; i < 60; i++) {
      feed(leafy(const []), [_strip]);
    }
    final hits = <MotionHit>[];
    for (var x = 5; x < 185; x += 14) {
      hits.addAll(feed(leafy([(x, 11, 6)]), [_strip]));
    }
    expect(hits.where((h) => h.kind == ZoneKind.crossing), isNotEmpty);
  });

  // A slow phone may only get ~1.5 frames a second through the loop.
  test('on a slow device a walker still crosses the strip', () {
    step = 0.7;
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_strip]);
    }
    final hits = <MotionHit>[];
    // The same walking speed as above (60 px/s), so 42 px between frames.
    for (var x = 5; x < 185; x += 42) {
      hits.addAll(feed(_scene(rnd, objects: [(x, 12, 5)]), [_strip]));
    }
    expect(hits.where((h) => h.kind == ZoneKind.crossing), isNotEmpty);
  });

  test('on a slow device flickering leaves still never count as a crossing (10 scenes)', () {
    step = 0.7;
    final hits = <MotionHit>[];
    for (var seed = 1; seed <= 10; seed++) {
      rnd = math.Random(seed * 101);
      engine = MotionEngine();
      t = 0;
      for (var i = 0; i < 160; i++) {
        hits.addAll(feed(leafy(const []), [_strip]));
      }
    }
    expect(hits, isEmpty);
  });

  test('the live preview reports moving objects', () {
    for (var i = 0; i < 8; i++) {
      feed(_scene(rnd), [_gate]);
    }
    feed(_scene(rnd, objects: [(40, 50, 8)]), [_gate]);
    expect(engine.lastBlobs, isNotEmpty);
    final (l, t, r, b) = engine.lastBlobs.first;
    expect(l, closeTo(40 / 192, 0.02));
    expect(t, closeTo(50 / 108, 0.03));
    expect(r - l, closeTo(8 / 192, 0.02));
    expect(b - t, closeTo(8 / 108, 0.03));
  });

  test('BGRA frames are shrunk to grey at ~256 px wide', () {
    const w = 768, h = 432, stride = w * 4;
    final bgra = Uint8List(stride * h);
    for (var i = 0; i < w * h; i++) {
      bgra[i * 4] = 10; // B
      bgra[i * 4 + 1] = 200; // G
      bgra[i * 4 + 2] = 100; // R
    }
    final g = GrayFrame.fromBgra(bgra, w, h, stride);
    expect(g.width, 256);
    expect(g.height, 144);
    expect(g.data[500], (100 * 77 + 200 * 150 + 10 * 29) >> 8);
  });
}
