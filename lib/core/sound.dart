enum SoundSensitivity {
  // How far above the camera's usual background noise a sound must rise (dB).
  low('Low', 24),
  medium('Medium', 18),
  high('High', 12);

  const SoundSensitivity(this.label, this.margin);
  final String label;
  final double margin;

  static SoundSensitivity parse(String? v) =>
      SoundSensitivity.values.firstWhere((s) => s.name == v, orElse: () => SoundSensitivity.medium);
}

class SoundSettings {
  const SoundSettings({this.enabled = false, this.sensitivity = SoundSensitivity.medium, this.savePictures = true});

  final bool enabled;
  final SoundSensitivity sensitivity;
  final bool savePictures; // save a picture of the moment, like motion events

  SoundSettings copyWith({bool? enabled, SoundSensitivity? sensitivity, bool? savePictures}) => SoundSettings(
    enabled: enabled ?? this.enabled,
    sensitivity: sensitivity ?? this.sensitivity,
    savePictures: savePictures ?? this.savePictures,
  );

  Map<String, Object> toJson() => {'enabled': enabled, 'sensitivity': sensitivity.name, 'savePictures': savePictures};

  factory SoundSettings.fromJson(Map<String, dynamic>? j) => j == null
      ? const SoundSettings()
      : SoundSettings(
          enabled: j['enabled'] as bool? ?? false,
          sensitivity: SoundSensitivity.parse(j['sensitivity'] as String?),
          savePictures: j['savePictures'] as bool? ?? true,
        );

  @override
  bool operator ==(Object other) =>
      other is SoundSettings &&
      other.enabled == enabled &&
      other.sensitivity == sensitivity &&
      other.savePictures == savePictures;

  @override
  int get hashCode => Object.hash(enabled, sensitivity, savePictures);
}
