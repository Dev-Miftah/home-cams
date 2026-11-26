enum NightMode {
  auto('Auto'),
  on('On'),
  off('Off');

  const NightMode(this.label);
  final String label;

  NightMode get next => NightMode.values[(index + 1) % NightMode.values.length];

  static NightMode parse(String? value) =>
      NightMode.values.firstWhere((m) => m.name == value, orElse: () => NightMode.auto);
}

class NightTuning {
  const NightTuning({
    required this.black,
    required this.white,
    required this.curve,
    required this.clarity,
    required this.sharpen,
    required this.denoise,
  });

  final double black; // input level mapped to pure black (lifts the grey IR haze)
  final double white;
  final List<(double, double)> curve; // tone curve points after levels; (0,0) implied
  final double clarity; // wide-radius local contrast
  final double sharpen; // fine edge sharpening
  final double denoise; // 0..1 blend toward an edge-aware 3×3 average
}

// Values were tuned on a real frame from these cameras (IR night view with a
// grey haze, darkest pixels ~39/255) using ffmpeg's colorlevels/curves/unsharp/
// cas, then carried over to the GPU shader in night_shader.dart.
enum NightPreset {
  soft(
    'Soft',
    NightTuning(
      black: 0.14,
      white: 1.0,
      curve: [(0.15, 0.2), (0.4, 0.5), (0.7, 0.78), (0.9, 0.9), (1.0, 0.96)],
      clarity: 0.6,
      sharpen: 0.55,
      denoise: 0.8,
    ),
  ),
  clear(
    'Clear',
    NightTuning(
      black: 0.14,
      white: 0.97,
      curve: [(0.25, 0.22), (0.5, 0.52), (0.75, 0.8)],
      clarity: 0.6,
      sharpen: 0.5,
      denoise: 0.6,
    ),
  ),
  strong(
    'Strong',
    NightTuning(
      black: 0.17,
      white: 0.95,
      curve: [(0.25, 0.2), (0.5, 0.52), (0.75, 0.82)],
      clarity: 1.0,
      sharpen: 0.75,
      denoise: 0.8,
    ),
  );

  const NightPreset(this.label, this.tuning);
  final String label;
  final NightTuning tuning;

  static NightPreset parse(String? value) =>
      NightPreset.values.firstWhere((p) => p.name == value, orElse: () => NightPreset.strong);
}
