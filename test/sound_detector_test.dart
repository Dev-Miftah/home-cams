import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:home_cams/core/sound.dart';
import 'package:home_cams/core/sound_detector.dart';

void main() {
  final rnd = math.Random(3);
  double noise(double base) => base + (rnd.nextDouble() - 0.5) * 4; // ±2 dB

  // Feeds [seconds] of levels, 10 blocks a second, and returns detection times.
  List<double> feed(SoundDetector d, double from, double seconds, double Function(double t) level) {
    final hits = <double>[];
    for (var i = 0; i < seconds * 10; i++) {
      final t = from + i / 10;
      if (d.add(level(t), t) != null) hits.add(t);
    }
    return hits;
  }

  test('steady background noise never triggers', () {
    final d = SoundDetector();
    expect(feed(d, 0, 60, (_) => noise(-55)), isEmpty);
    expect(d.background, closeTo(-55, 2));
  });

  test('a short loud sound (a bang, a shout) triggers once', () {
    final d = SoundDetector();
    feed(d, 0, 10, (_) => noise(-55));
    final hits = feed(d, 10, 5, (t) => t >= 11 && t < 11.4 ? -20 : noise(-55));
    expect(hits, hasLength(1));
    expect(hits.first, closeTo(11.1, 0.15));
  });

  test('sensitivity sets how much louder than the background a sound must be', () {
    double? peakAt(SoundSensitivity s, double loudness) {
      final d = SoundDetector(sensitivity: s);
      feed(d, 0, 10, (_) => -60.0 + 0.0);
      double? hit;
      for (var i = 0; i < 5; i++) {
        hit ??= d.add(loudness, 10 + i / 10);
      }
      return hit;
    }

    expect(peakAt(SoundSensitivity.high, -45), isNotNull, reason: '+15 dB is enough on High');
    expect(peakAt(SoundSensitivity.medium, -45), isNull, reason: 'but not on Medium (18 dB)');
    expect(peakAt(SoundSensitivity.low, -40), isNull, reason: 'nor +20 dB on Low (24 dB)');
    expect(peakAt(SoundSensitivity.low, -30), isNotNull);
  });

  test('nothing triggers while warming up, or more than once per 10 s', () {
    final d = SoundDetector();
    expect(feed(d, 0, 2, (t) => t < 1 ? -60 : -10), isEmpty, reason: 'first 3 s are warm-up');
    feed(d, 2, 10, (_) => noise(-60));
    final hits = feed(d, 12, 20, (t) => (t * 10).round() % 30 < 3 ? -15 : noise(-60));
    expect(hits.length, lessThanOrEqualTo(2), reason: 'a sound every 3 s still gives at most one per 10 s');
  });

  test('a new noise that stays loud becomes the background instead of triggering forever', () {
    final d = SoundDetector();
    feed(d, 0, 10, (_) => noise(-60));
    final hits = feed(d, 10, 120, (_) => noise(-30)); // a generator starts and keeps running
    expect(hits, hasLength(1), reason: 'one detection when it starts');
    expect(d.background, greaterThan(-40), reason: 'then it is the new normal');
  });

  test('very faint sounds in a silent place do not count', () {
    final d = SoundDetector(sensitivity: SoundSensitivity.high);
    feed(d, 0, 10, (_) => -95);
    expect(feed(d, 10, 2, (_) => -70), isEmpty, reason: 'below the -60 dBFS floor');
    expect(feed(d, 12, 2, (_) => -50), isEmpty, reason: 'High needs at least -48 dBFS');
  });

  test('gaps of silence in the audio do not make ordinary noise count', () {
    final d = SoundDetector();
    feed(d, 0, 10, (_) => noise(-52));
    // A cloud chunk drops out for 2 s, then the same road noise comes back.
    final hits = feed(d, 10, 30, (t) => t < 12 ? -100 : noise(-50));
    expect(hits, isEmpty);
    expect(d.background, greaterThanOrEqualTo(SoundDetector.floor));
  });

  test('block level of silence, a full-scale tone and half scale', () {
    Uint8List tone(double amp) {
      final b = ByteData(1600);
      for (var i = 0; i < 800; i++) {
        b.setInt16(i * 2, (amp * 32767 * math.sin(2 * math.pi * 440 * i / 8000)).round(), Endian.little);
      }
      return b.buffer.asUint8List();
    }

    expect(blockLevel(Uint8List(1600)), -100);
    expect(blockLevel(tone(1)), closeTo(-3, 0.2), reason: 'a full-scale sine is −3 dBFS RMS');
    expect(blockLevel(tone(0.5)), closeTo(-9, 0.2));
  });
}
