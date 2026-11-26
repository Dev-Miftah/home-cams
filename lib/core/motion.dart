import 'dart:math' as math;

enum ZoneKind {
  area('Area', 'Any movement inside the box'),
  crossing('Crossing', 'Something travelling across the strip');

  const ZoneKind(this.label, this.hint);
  final String label;
  final String hint;

  static ZoneKind parse(String? v) => ZoneKind.values.firstWhere((k) => k.name == v, orElse: () => ZoneKind.area);
}

enum MotionSensitivity {
  low('Low'),
  medium('Medium'),
  high('High');

  const MotionSensitivity(this.label);
  final String label;

  static MotionSensitivity parse(String? v) =>
      MotionSensitivity.values.firstWhere((s) => s.name == v, orElse: () => MotionSensitivity.medium);
}

// Rectangle in picture coordinates normalised to 0..1, so zones survive the
// switch between the small grid stream and the HD stream.
class MotionZone {
  const MotionZone({
    required this.id,
    required this.kind,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  factory MotionZone.fromCorners(String id, ZoneKind kind, double x0, double y0, double x1, double y1) {
    double c(double v) => v.clamp(0.0, 1.0);
    return MotionZone(
      id: id,
      kind: kind,
      left: c(math.min(x0, x1)),
      top: c(math.min(y0, y1)),
      right: c(math.max(x0, x1)),
      bottom: c(math.max(y0, y1)),
    );
  }

  final String id;
  final ZoneKind kind;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;

  // A crossing strip is tracked along its long side.
  bool get horizontal => width >= height;

  Map<String, Object> toJson() => {'id': id, 'kind': kind.name, 'l': left, 't': top, 'r': right, 'b': bottom};

  factory MotionZone.fromJson(Map<String, dynamic> j) => MotionZone(
    id: j['id'] as String,
    kind: ZoneKind.parse(j['kind'] as String?),
    left: (j['l'] as num).toDouble(),
    top: (j['t'] as num).toDouble(),
    right: (j['r'] as num).toDouble(),
    bottom: (j['b'] as num).toDouble(),
  );
}

class MotionSettings {
  const MotionSettings({
    this.enabled = false,
    this.sensitivity = MotionSensitivity.medium,
    this.onlyPeople = false,
    this.highDetail = false,
    this.zones = const [],
  });

  final bool enabled;
  final MotionSensitivity sensitivity;
  final bool onlyPeople; // save only when Apple's person detector sees someone
  final bool highDetail; // watch the HD stream: small, far-away things show up better
  final List<MotionZone> zones;

  MotionSettings copyWith({
    bool? enabled,
    MotionSensitivity? sensitivity,
    bool? onlyPeople,
    bool? highDetail,
    List<MotionZone>? zones,
  }) => MotionSettings(
    enabled: enabled ?? this.enabled,
    sensitivity: sensitivity ?? this.sensitivity,
    onlyPeople: onlyPeople ?? this.onlyPeople,
    highDetail: highDetail ?? this.highDetail,
    zones: zones ?? this.zones,
  );

  Map<String, Object> toJson() => {
    'enabled': enabled,
    'sensitivity': sensitivity.name,
    'onlyPeople': onlyPeople,
    'highDetail': highDetail,
    'zones': zones.map((z) => z.toJson()).toList(),
  };

  factory MotionSettings.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const MotionSettings();
    return MotionSettings(
      enabled: j['enabled'] as bool? ?? false,
      sensitivity: MotionSensitivity.parse(j['sensitivity'] as String?),
      onlyPeople: j['onlyPeople'] as bool? ?? false,
      highDetail: j['highDetail'] as bool? ?? false,
      zones: [
        for (final z in (j['zones'] as List? ?? const [])) MotionZone.fromJson((z as Map).cast<String, dynamic>()),
      ],
    );
  }
}
