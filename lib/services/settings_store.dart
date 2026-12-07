import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/camera_config.dart';

class AppPrefs {
  const AppPrefs({
    this.keepAwake = true,
    this.alwaysOnTop = false,
    this.cloudAppKey = '',
    this.cloudAppSecret = '',
    this.cloudHost = '',
    this.motionKeepDays = 7,
    this.motionMaxMb = 1024,
    this.motionSavePictures = true,
    this.hdPausedUntil = const {},
  });

  final bool keepAwake;
  final bool alwaysOnTop;
  final String cloudAppKey;
  final String cloudAppSecret;
  final String cloudHost; // empty → EzvizCloud.defaultHost
  final int motionKeepDays; // motion pictures older than this are deleted
  final int motionMaxMb; // and the oldest go first past this total size
  final bool motionSavePictures; // off: detections only show the badge
  final Map<String, int> hdPausedUntil; // camera id → epoch ms: grid shows the small stream until then

  bool get cloudReady => cloudAppKey.isNotEmpty && cloudAppSecret.isNotEmpty;

  AppPrefs copyWith({
    bool? keepAwake,
    bool? alwaysOnTop,
    String? cloudAppKey,
    String? cloudAppSecret,
    String? cloudHost,
    int? motionKeepDays,
    int? motionMaxMb,
    bool? motionSavePictures,
    Map<String, int>? hdPausedUntil,
  }) => AppPrefs(
    keepAwake: keepAwake ?? this.keepAwake,
    alwaysOnTop: alwaysOnTop ?? this.alwaysOnTop,
    cloudAppKey: cloudAppKey ?? this.cloudAppKey,
    cloudAppSecret: cloudAppSecret ?? this.cloudAppSecret,
    cloudHost: cloudHost ?? this.cloudHost,
    motionKeepDays: motionKeepDays ?? this.motionKeepDays,
    motionMaxMb: motionMaxMb ?? this.motionMaxMb,
    motionSavePictures: motionSavePictures ?? this.motionSavePictures,
    hdPausedUntil: hdPausedUntil ?? this.hdPausedUntil,
  );
}

class SettingsStore {
  final _prefs = SharedPreferencesAsync();

  static const _camerasKey = 'cameras.v1';
  static const _keepAwakeKey = 'keepAwake';
  static const _alwaysOnTopKey = 'alwaysOnTop';
  static const _cloudKeyKey = 'cloud.appKey';
  static const _cloudSecretKey = 'cloud.appSecret';
  static const _cloudHostKey = 'cloud.host';
  static const _motionKeepDaysKey = 'motion.keepDays';
  static const _motionMaxMbKey = 'motion.maxMb';
  static const _motionSaveKey = 'motion.savePictures';
  static const _hdPausedKey = 'hd.pausedUntil';

  Future<List<CameraConfig>> loadCameras() async {
    final raw = await _prefs.getString(_camerasKey);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return list.map(CameraConfig.fromJson).toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> saveCameras(List<CameraConfig> cameras) =>
      _prefs.setString(_camerasKey, jsonEncode(cameras.map((c) => c.toJson()).toList()));

  Future<AppPrefs> loadPrefs() async => AppPrefs(
    keepAwake: await _prefs.getBool(_keepAwakeKey) ?? true,
    alwaysOnTop: await _prefs.getBool(_alwaysOnTopKey) ?? false,
    cloudAppKey: await _prefs.getString(_cloudKeyKey) ?? '',
    cloudAppSecret: await _prefs.getString(_cloudSecretKey) ?? '',
    cloudHost: await _prefs.getString(_cloudHostKey) ?? '',
    motionKeepDays: await _prefs.getInt(_motionKeepDaysKey) ?? 7,
    motionMaxMb: await _prefs.getInt(_motionMaxMbKey) ?? 1024,
    motionSavePictures: await _prefs.getBool(_motionSaveKey) ?? true,
    hdPausedUntil: _intMap(await _prefs.getString(_hdPausedKey)),
  );

  static Map<String, int> _intMap(String? raw) {
    if (raw == null) return const {};
    try {
      return (jsonDecode(raw) as Map).map((k, v) => MapEntry(k as String, (v as num).toInt()));
    } on Object {
      return const {};
    }
  }

  Future<void> savePrefs(AppPrefs prefs) async {
    await _prefs.setBool(_keepAwakeKey, prefs.keepAwake);
    await _prefs.setBool(_alwaysOnTopKey, prefs.alwaysOnTop);
    await _prefs.setString(_cloudKeyKey, prefs.cloudAppKey);
    await _prefs.setString(_cloudSecretKey, prefs.cloudAppSecret);
    await _prefs.setString(_cloudHostKey, prefs.cloudHost);
    await _prefs.setInt(_motionKeepDaysKey, prefs.motionKeepDays);
    await _prefs.setInt(_motionMaxMbKey, prefs.motionMaxMb);
    await _prefs.setBool(_motionSaveKey, prefs.motionSavePictures);
    await _prefs.setString(_hdPausedKey, jsonEncode(prefs.hdPausedUntil));
  }
}
