import 'dart:math' as math;
import 'dart:typed_data';

import 'motion.dart';

class GrayFrame {
  const GrayFrame(this.data, this.width, this.height);
  final Uint8List data;
  final int width;
  final int height;

  // Box-averaged luma at ~[target] px wide: cheap, and averaging smooths sensor noise.
  factory GrayFrame.fromBgra(Uint8List bgra, int width, int height, int stride, {int target = 256}) {
    final f = math.max(1, (width / target).ceil());
    final gw = width ~/ f, gh = height ~/ f;
    final out = Uint8List(gw * gh);
    // Sample a 2x2 grid inside each block; plenty for motion and 4x cheaper on HD.
    final step = math.max(1, f ~/ 2);
    var i = 0;
    for (var gy = 0; gy < gh; gy++) {
      for (var gx = 0; gx < gw; gx++) {
        var sum = 0, n = 0;
        for (var y = gy * f; y < gy * f + f; y += step) {
          final row = y * stride;
          for (var x = gx * f; x < gx * f + f; x += step) {
            final o = row + x * 4;
            sum += (bgra[o + 2] * 77 + bgra[o + 1] * 150 + bgra[o] * 29) >> 8;
            n++;
          }
        }
        out[i++] = sum ~/ n;
      }
    }
    return GrayFrame(out, gw, gh);
  }
}

class MotionHit {
  const MotionHit(this.zoneId, this.kind, this.left, this.top, this.right, this.bottom);
  final String zoneId;
  final ZoneKind kind;
  // Where the movement was, normalised to the whole picture.
  final double left, top, right, bottom;
}

class _Tuning {
  const _Tuning(this.diff, this.minFraction, this.minPixels);
  final int diff; // per-pixel change (0..255) that counts as movement
  final double minFraction; // share of the zone that must move
  final int minPixels;

  // Object size matters more than zone share: a far-away head is only a few
  // pixels at the working size, even in a big zone.
  static _Tuning of(MotionSensitivity s) => switch (s) {
    MotionSensitivity.low => const _Tuning(28, 0.003, 12),
    MotionSensitivity.medium => const _Tuning(20, 0.0008, 6),
    MotionSensitivity.high => const _Tuning(14, 0.0002, 4),
  };
}

class _ZoneState {
  _ZoneState(this.x0, this.y0, this.x1, this.y1, this.frameW, this.frameH, GrayFrame f)
    : mean = Float32List((x1 - x0) * (y1 - y0)),
      variance = Float32List((x1 - x0) * (y1 - y0)) {
    reset(f);
  }

  final int x0, y0, x1, y1, frameW, frameH;
  // Per-pixel background brightness and how much it normally wobbles: spots
  // with swaying leaves or flickering sun learn a high variance and need a
  // much bigger change before they count as movement.
  final Float32List mean;
  final Float32List variance;
  int streak = 0;
  int frames = 0;
  double cooldownUntil = 0;
  double lastMovingAt = -1e9;
  final track = <(double, double, int)>[]; // (time, position along the strip, size)

  int get w => x1 - x0;
  int get h => y1 - y0;

  bool matches(int ax0, int ay0, int ax1, int ay1, GrayFrame f) =>
      ax0 == x0 && ay0 == y0 && ax1 == x1 && ay1 == y1 && f.width == frameW && f.height == frameH;

  void reset(GrayFrame f) {
    var i = 0;
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        mean[i] = f.data[y * f.width + x].toDouble();
        variance[i] = 25;
        i++;
      }
    }
    streak = 0;
    frames = 0;
    track.clear();
  }
}

class _Blob {
  int count = 0, sx = 0, sy = 0;
  int x0 = 1 << 30, y0 = 1 << 30, x1 = -1, y1 = -1;

  void add(int x, int y) {
    count++;
    sx += x;
    sy += y;
    if (x < x0) x0 = x;
    if (y < y0) y0 = y;
    if (x > x1) x1 = x;
    if (y > y1) y1 = y;
  }
}

// One per camera. Feed it frames a few times a second; it returns zone hits.
class MotionEngine {
  final _zones = <String, _ZoneState>{};
  Uint8List? _globalBg;
  int _settleFrames = 0;
  // Seconds between frames, smoothed. The tracking limits below are tuned for
  // 4 fps; a slower device stretches them so a walker still forms a track.
  double _interval = 0.25;
  double? _lastT;

  // What looked like a moving object in the last frame (normalised l, t, r, b),
  // for the live preview while drawing zones.
  List<(double, double, double, double)> lastBlobs = const [];

  static const _areaStreak = 2; // consecutive moving frames (~0.5 s at 4 fps)
  static const _crossDistance = 0.35; // share of the strip the object must travel
  static const _crossStraightness = 0.6; // net travel / total travel
  static const _crossWindow = 5.0; // seconds
  static const _trackGap = 1.5; // seconds without movement before forgetting a track
  // People move smoothly: at 4 fps a walker covers well under a quarter of a
  // strip per frame. Bigger hops are a different object (or leaf flicker).
  static const _trackJump = 0.25;
  static const _trackPoints = 4; // ~1 s of steady movement
  static const _trackMaxGap = 0.6; // s; a real walker is seen frame after frame
  static const _trackSizeRatio = 3.0; // and stays roughly the same size
  static const _warmupFrames = 8; // ~2 s to learn a fresh zone before judging it
  static const _zoneCooldown = 3.0;
  static const _flashShare = 0.35; // whole-picture change = lighting, not motion
  static const _gustShare = 0.5; // half a zone moving at once = wind gust or exposure change
  static const _maxBlobShare = 0.4; // a single "object" bigger than this isn't one
  static const _dominantShare = 0.35; // the tracked object must be the main movement
  static const _varianceK = 3.0; // movement must exceed this many "normal wobbles"

  static const allZone = MotionZone(id: '_all', kind: ZoneKind.area, left: 0, top: 0, right: 1, bottom: 1);

  List<MotionHit> process(GrayFrame f, List<MotionZone> zones, MotionSensitivity sensitivity, double t) {
    final active = zones.isEmpty ? const [allZone] : zones;
    lastBlobs = const [];
    if (_lastT != null && t > _lastT!) _interval = _interval * 0.8 + (t - _lastT!).clamp(0.25, 2.0) * 0.2;
    _lastT = t;
    if (_lightingChanged(f)) {
      for (final s in _zones.values) {
        s.reset(f);
      }
      _settleFrames = 2;
      return const [];
    }
    if (_settleFrames > 0) {
      _settleFrames--;
      for (final z in active) {
        _stateFor(z, f)?.reset(f);
      }
      return const [];
    }

    final tune = _Tuning.of(sensitivity);
    final hits = <MotionHit>[];
    final blobs = <(double, double, double, double)>[];
    final keep = <String>{};
    for (final zone in active) {
      keep.add(zone.id);
      final fresh = !_zones.containsKey(zone.id);
      final s = _stateFor(zone, f);
      if (s == null || fresh) continue;
      final hit = _processZone(zone, s, f, tune, t, blobs);
      if (hit != null) hits.add(hit);
    }
    _zones.removeWhere((id, _) => !keep.contains(id));
    lastBlobs = blobs;
    return hits;
  }

  _ZoneState? _stateFor(MotionZone z, GrayFrame f) {
    final x0 = (z.left * f.width).floor().clamp(0, f.width - 1);
    final y0 = (z.top * f.height).floor().clamp(0, f.height - 1);
    final x1 = (z.right * f.width).ceil().clamp(x0 + 2, f.width);
    final y1 = (z.bottom * f.height).ceil().clamp(y0 + 2, f.height);
    if (x1 - x0 < 2 || y1 - y0 < 2) return null;
    final existing = _zones[z.id];
    if (existing != null && existing.matches(x0, y0, x1, y1, f)) return existing;
    return _zones[z.id] = _ZoneState(x0, y0, x1, y1, f.width, f.height, f);
  }

  bool _lightingChanged(GrayFrame f) {
    final bg = _globalBg;
    if (bg == null || bg.length != f.data.length) {
      _globalBg = Uint8List.fromList(f.data);
      return false;
    }
    var changed = 0, n = 0;
    for (var i = 0; i < f.data.length; i += 3) {
      if ((f.data[i] - bg[i]).abs() > 40) changed++;
      n++;
    }
    for (var i = 0; i < f.data.length; i++) {
      bg[i] = (bg[i] * 0.8 + f.data[i] * 0.2).round();
    }
    final flash = changed / n > _flashShare;
    if (flash) _globalBg = Uint8List.fromList(f.data);
    return flash;
  }

  MotionHit? _processZone(
    MotionZone zone,
    _ZoneState s,
    GrayFrame f,
    _Tuning tune,
    double t,
    List<(double, double, double, double)> preview,
  ) {
    final w = s.w, h = s.h, area = w * h;
    final mask = Uint8List(area);
    for (var y = 0; y < h; y++) {
      final row = (s.y0 + y) * f.width + s.x0;
      for (var x = 0; x < w; x++) {
        final i = y * w + x;
        final d = f.data[row + x] - s.mean[i];
        final limit = math.max(tune.diff.toDouble(), _varianceK * math.sqrt(s.variance[i]));
        final moving = d.abs() > limit;
        if (moving) mask[i] = 1;
        // Brightness: learn slowly where something is moving so a passer-by
        // doesn't melt into the background. Wobble: learn at one pace
        // everywhere, so flickering leaves reach their true (high) level.
        s.mean[i] += d * (moving ? 0.01 : 0.06);
        s.variance[i] = (s.variance[i] + (d * d - s.variance[i]) * 0.05).clamp(4.0, 2500.0);
      }
    }

    // Shapes of touching moving pixels (4-connected).
    final blobs = <_Blob>[];
    final stack = <int>[];
    var total = 0;
    for (var start = 0; start < area; start++) {
      if (mask[start] != 1) continue;
      final b = _Blob();
      mask[start] = 2;
      stack.add(start);
      while (stack.isNotEmpty) {
        final i = stack.removeLast();
        final x = i % w, y = i ~/ w;
        b.add(x, y);
        if (x > 0 && mask[i - 1] == 1) {
          mask[i - 1] = 2;
          stack.add(i - 1);
        }
        if (x < w - 1 && mask[i + 1] == 1) {
          mask[i + 1] = 2;
          stack.add(i + 1);
        }
        if (y > 0 && mask[i - w] == 1) {
          mask[i - w] = 2;
          stack.add(i - w);
        }
        if (y < h - 1 && mask[i + w] == 1) {
          mask[i + w] = 2;
          stack.add(i + w);
        }
      }
      if (b.count >= 2) {
        // Single pixels are sensor noise; drop them from every count.
        blobs.add(b);
        total += b.count;
      }
    }
    _joinPieces(blobs, tune.minPixels);

    final gust = total > area * _gustShare;
    _Blob? main;
    var significant = 0; // pixels in object-sized shapes (specks don't compete)
    for (final b in blobs) {
      if (b.count < tune.minPixels || b.count > area * _maxBlobShare) continue;
      significant += b.count;
      if (main == null || b.count > main.count) main = b;
    }
    if (!gust) {
      for (final b in blobs) {
        if (b.count < tune.minPixels || b.count > area * _maxBlobShare || preview.length >= 12) continue;
        preview.add(_norm(s, f, b));
      }
    }

    if (++s.frames <= _warmupFrames) return null;
    final object = gust ? null : main;
    final moving = object != null && (zone.kind == ZoneKind.crossing || object.count / area >= tune.minFraction);
    if (moving) s.lastMovingAt = t;

    if (zone.kind == ZoneKind.area) {
      s.streak = moving ? s.streak + 1 : 0;
      if (s.streak >= _areaStreak && t >= s.cooldownUntil) {
        s.cooldownUntil = t + _zoneCooldown;
        return _hit(zone, s, f, object!);
      }
      return null;
    }

    // Crossing strip: follow one solid object, not scattered flicker.
    final slow = math.max(1.0, _interval / 0.3); // the 4 fps loop runs at ~0.3 s a frame
    if (gust || t - s.lastMovingAt > math.max(_trackGap, 2.5 * _interval)) s.track.clear();
    if (!moving || object.count < significant * _dominantShare) return null;
    final pos = zone.horizontal ? (object.sx / object.count) / w : (object.sy / object.count) / h;
    if (s.track.isNotEmpty) {
      final (lastT, lastPos, lastSize) = s.track.last;
      final ratio = object.count / lastSize;
      if ((pos - lastPos).abs() > _trackJump * math.min(slow, 2.0) ||
          t - lastT > _trackMaxGap * slow ||
          ratio > _trackSizeRatio ||
          ratio < 1 / _trackSizeRatio) {
        s.track.clear();
      }
    }
    s.track.add((t, pos, object.count));
    s.track.removeWhere((p) => t - p.$1 > _crossWindow);
    if (s.track.length < _trackPoints || t < s.cooldownUntil) return null;
    final net = s.track.last.$2 - s.track.first.$2;
    var path = 0.0;
    for (var i = 1; i < s.track.length; i++) {
      path += (s.track[i].$2 - s.track[i - 1].$2).abs();
    }
    if (net.abs() >= _crossDistance && path > 0 && net.abs() / path >= _crossStraightness) {
      s.track.clear();
      s.cooldownUntil = t + _zoneCooldown;
      return _hit(zone, s, f, object);
    }
    return null;
  }

  // A person's head, shirt and legs often move as separate patches: join
  // object-sized pieces whose boxes are within 2 px. Specks (leaf flicker)
  // never take part, so they can't snowball into a fake object.
  static void _joinPieces(List<_Blob> blobs, int minPiece) {
    var merged = true;
    while (merged) {
      merged = false;
      for (var i = 0; i < blobs.length && !merged; i++) {
        final a = blobs[i];
        if (a.count < minPiece) continue;
        for (var j = i + 1; j < blobs.length; j++) {
          final b = blobs[j];
          if (b.count < minPiece) continue;
          if (b.x0 > a.x1 + 2 || a.x0 > b.x1 + 2 || b.y0 > a.y1 + 2 || a.y0 > b.y1 + 2) continue;
          a
            ..count += b.count
            ..sx += b.sx
            ..sy += b.sy
            ..x0 = math.min(a.x0, b.x0)
            ..y0 = math.min(a.y0, b.y0)
            ..x1 = math.max(a.x1, b.x1)
            ..y1 = math.max(a.y1, b.y1);
          blobs.removeAt(j);
          merged = true;
          break;
        }
      }
    }
  }

  static (double, double, double, double) _norm(_ZoneState s, GrayFrame f, _Blob b) =>
      ((s.x0 + b.x0) / f.width, (s.y0 + b.y0) / f.height, (s.x0 + b.x1 + 1) / f.width, (s.y0 + b.y1 + 1) / f.height);

  static MotionHit _hit(MotionZone zone, _ZoneState s, GrayFrame f, _Blob b) {
    final (l, t, r, bt) = _norm(s, f, b);
    return MotionHit(zone.id, zone.kind, l, t, r, bt);
  }
}
