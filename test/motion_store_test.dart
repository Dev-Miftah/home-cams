import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/core/event_picture.dart';
import 'package:home_cams/core/motion.dart';
import 'package:home_cams/core/night_filter.dart';
import 'package:home_cams/services/motion_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

// Hazy grey night frame like the IR view: values squeezed into 40..200.
Uint8List _hazyFrame(int w, int h, {int stride = 0}) {
  final s = stride == 0 ? w * 4 : stride;
  final out = Uint8List(s * h);
  final rnd = math.Random(3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final v = (40 + (x / w) * 120 + (y / h) * 40 + rnd.nextInt(8)).round().clamp(0, 255);
      final o = y * s + x * 4;
      out[o] = v;
      out[o + 1] = v;
      out[o + 2] = v;
      out[o + 3] = 255;
    }
  }
  return out;
}

double _std(img.Image im) {
  var sum = 0.0, sq = 0.0, n = 0;
  for (final p in im) {
    final l = p.luminance.toDouble();
    sum += l;
    sq += l * l;
    n++;
  }
  final m = sum / n;
  return math.sqrt(sq / n - m * m);
}

void main() {
  late Directory tmp;
  late MotionStore store;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('homecams_motion_test');
    store = MotionStore(tmp);
  });

  tearDown(() => tmp.delete(recursive: true));

  group('MotionStore', () {
    test('saves into camera/day folders and lists newest first', () async {
      final a = DateTime(2026, 11, 26, 2, 14, 5);
      final b = DateTime(2026, 11, 26, 3, 1, 59);
      await store.save('Camera 1', 'Motion', a, Uint8List.fromList([1, 2, 3]));
      final path = await store.save('Camera 1', 'Person', b, Uint8List.fromList([4, 5]));
      await store.save('Camera 1', 'Person', b, Uint8List.fromList([6])); // same second

      expect(path, '${tmp.path}/Camera 1/2026-11-26/03.01.59 Person.jpg');
      final events = await store.list();
      expect(events, hasLength(3));
      expect(events.first.time, b);
      expect(events.first.label, 'Person');
      expect(events.last.label, 'Motion');
      expect(events.map((e) => e.camera).toSet(), {'Camera 1'});
      expect(File('${tmp.path}/Camera 1/2026-11-26/03.01.59 Person-2.jpg').existsSync(), isTrue);
    });

    test('cleanup drops pictures older than the keep period and empty folders', () async {
      final now = DateTime(2026, 11, 26, 12);
      await store.save('Cam', 'Motion', now.subtract(const Duration(days: 9)), Uint8List(10));
      await store.save('Cam', 'Motion', now.subtract(const Duration(days: 1)), Uint8List(10));
      final deleted = await store.cleanup(keepDays: 7, maxBytes: 1 << 30, now: now);
      expect(deleted, 1);
      expect(await store.list(), hasLength(1));
      expect(Directory('${tmp.path}/Cam/2026-11-17').existsSync(), isFalse);
    });

    test('cleanup keeps total size under the limit, oldest first', () async {
      final now = DateTime(2026, 11, 26, 12);
      for (var i = 0; i < 5; i++) {
        await store.save('Cam', 'Motion', now.subtract(Duration(minutes: 10 - i)), Uint8List(1000));
      }
      await store.cleanup(keepDays: 30, maxBytes: 2500, now: now);
      final left = await store.list();
      expect(left, hasLength(2));
      expect(left.first.time, now.subtract(const Duration(minutes: 6)), reason: 'newest kept');
    });
  });

  group('event pictures', () {
    test('night filter lifts the haze and adds contrast, like the GPU shader', () {
      const w = 320, h = 180;
      final frame = _hazyFrame(w, h);
      final plain = img.decodeJpg(encodeEventPicture(EventFrame(bgra: frame, width: w, height: h, stride: w * 4)))!;
      final night = img.decodeJpg(
        encodeEventPicture(
          EventFrame(bgra: frame, width: w, height: h, stride: w * 4, night: NightPreset.strong.tuning),
        ),
      )!;
      expect(night.width, w);
      expect(_std(night), greaterThan(_std(plain) * 1.2));
    });

    test('draws an orange box around what moved and handles padded rows', () {
      const w = 200, h = 120, stride = 208 * 4; // mpv can pad rows
      final frame = _hazyFrame(w, h, stride: stride);
      final out = img.decodeJpg(
        encodeEventPicture(EventFrame(bgra: frame, width: w, height: h, stride: stride, box: (0.4, 0.4, 0.6, 0.6))),
      )!;
      final edge = out.getPixel((0.4 * w).round() - 4, (0.5 * h).round()); // left side of the box (with padding)
      expect(edge.r, greaterThan(200));
      expect(edge.b, lessThan(110));
    });
  });

  test('zones and motion settings survive a save', () {
    const cam = CameraConfig(
      id: 'BE1',
      name: 'Gate',
      motion: MotionSettings(
        enabled: true,
        sensitivity: MotionSensitivity.high,
        onlyPeople: true,
        highDetail: true,
        zones: [MotionZone(id: 'z1', kind: ZoneKind.crossing, left: 0.1, top: 0.05, right: 0.9, bottom: 0.2)],
      ),
    );
    final back = CameraConfig.fromJson(cam.toJson());
    expect(back.toJson(), cam.toJson());
    expect(back.motion.zones.single.horizontal, isTrue);
    expect(
      cam.sameStreamAs(cam.copyWith(motion: const MotionSettings())),
      isTrue,
      reason: 'changing zones must not restart the video',
    );
  });
}
