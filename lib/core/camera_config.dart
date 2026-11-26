import 'camera_brand.dart';
import 'motion.dart';
import 'night_filter.dart';

class CameraConfig {
  const CameraConfig({
    required this.id,
    required this.name,
    this.brand = CameraBrand.ezviz,
    this.serial = '',
    this.host = '',
    this.port = 554,
    this.username = 'admin',
    this.code = '',
    this.mainPath = defaultMainPath,
    this.subPath = defaultSubPath,
    this.mainUrl = '',
    this.subUrl = '',
    this.hdInGrid = false,
    this.cloudFallback = true,
    this.nightMode = NightMode.auto,
    this.nightPreset = NightPreset.strong,
    this.motion = const MotionSettings(),
  });

  // A new camera with the brand's usual user name and stream paths.
  factory CameraConfig.create(CameraBrand brand, String name) => CameraConfig(
    id: newId(),
    name: name,
    brand: brand,
    username: brand.defaultUser,
    mainPath: brand.mainPath,
    subPath: brand.subPath,
  );

  static String newId() => 'cam-${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

  static const defaultMainPath = '/h264/ch1/main/av_stream';
  static const defaultSubPath = '/h264/ch1/sub/av_stream';

  final String id;
  final String name;
  final CameraBrand brand;
  final String serial; // EZVIZ only: identifies the camera on the EZVIZ cloud
  final String host;
  final int port;
  final String username;
  final String code; // password (EZVIZ: the verification code on the sticker)
  final String mainPath;
  final String subPath;
  final String mainUrl; // "Other" cameras: full RTSP addresses
  final String subUrl;
  final bool hdInGrid;
  final bool cloudFallback; // play through EZVIZ cloud when not reachable on this Wi-Fi
  final NightMode nightMode;
  final NightPreset nightPreset;
  final MotionSettings motion;

  bool get hasLocal => brand.usesUrls ? mainUrl.isNotEmpty : host.isNotEmpty && code.isNotEmpty;

  // Camera search tells cameras apart by logging in. Only EZVIZ verification codes
  // are unique per camera; other brands often share one password, and trying it on
  // every camera on the network could lock them out.
  bool get locatable => brand == CameraBrand.ezviz && code.isNotEmpty;

  bool canUseCloud({required bool cloudReady}) => brand.cloud && cloudReady && cloudFallback && serial.isNotEmpty;

  bool canPlay({required bool cloudReady}) => hasLocal || canUseCloud(cloudReady: cloudReady);

  // Where the camera answers on the local network (used for the quick LAN check).
  String get lanHost => brand.usesUrls ? (Uri.tryParse(mainUrl)?.host ?? '') : host;
  int get lanPort {
    if (!brand.usesUrls) return port;
    final p = Uri.tryParse(mainUrl)?.port ?? 0;
    return p > 0 ? p : 554;
  }

  String streamUrl({required bool hd}) {
    if (brand.usesUrls) return _withLogin(hd || subUrl.isEmpty ? mainUrl : subUrl);
    final p = (hd ? mainPath : subPath);
    return 'rtsp://${_login()}$host:$port${p.startsWith('/') ? p : '/$p'}';
  }

  String _login() {
    if (username.isEmpty && code.isEmpty) return '';
    return '${Uri.encodeComponent(username)}:${Uri.encodeComponent(code)}@';
  }

  // Adds the user name / password to a typed address unless it already has them.
  String _withLogin(String url) {
    final i = url.indexOf('://');
    if (i < 0 || url.substring(i + 3).split('/').first.contains('@')) return url;
    return '${url.substring(0, i + 3)}${_login()}${url.substring(i + 3)}';
  }

  // Same stream address, ignoring presentation-only fields like name or night mode.
  bool sameStreamAs(CameraConfig other) =>
      brand == other.brand &&
      host == other.host &&
      port == other.port &&
      username == other.username &&
      code == other.code &&
      mainPath == other.mainPath &&
      subPath == other.subPath &&
      mainUrl == other.mainUrl &&
      subUrl == other.subUrl &&
      hdInGrid == other.hdInGrid &&
      serial == other.serial &&
      cloudFallback == other.cloudFallback;

  CameraConfig copyWith({
    String? name,
    CameraBrand? brand,
    String? serial,
    String? host,
    int? port,
    String? username,
    String? code,
    String? mainPath,
    String? subPath,
    String? mainUrl,
    String? subUrl,
    bool? hdInGrid,
    bool? cloudFallback,
    NightMode? nightMode,
    NightPreset? nightPreset,
    MotionSettings? motion,
  }) {
    return CameraConfig(
      id: id,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      serial: serial ?? this.serial,
      host: host ?? this.host,
      port: port ?? this.port,
      username: username ?? this.username,
      code: code ?? this.code,
      mainPath: mainPath ?? this.mainPath,
      subPath: subPath ?? this.subPath,
      mainUrl: mainUrl ?? this.mainUrl,
      subUrl: subUrl ?? this.subUrl,
      hdInGrid: hdInGrid ?? this.hdInGrid,
      cloudFallback: cloudFallback ?? this.cloudFallback,
      nightMode: nightMode ?? this.nightMode,
      nightPreset: nightPreset ?? this.nightPreset,
      motion: motion ?? this.motion,
    );
  }

  // Switching brand keeps the address and password but takes the new brand's paths.
  CameraConfig withBrand(CameraBrand b) => copyWith(
    brand: b,
    username: username.isEmpty || username == brand.defaultUser ? b.defaultUser : username,
    mainPath: b.mainPath,
    subPath: b.subPath,
  );

  Map<String, Object> toJson() => {
    'id': id,
    'name': name,
    'brand': brand.name,
    'serial': serial,
    'host': host,
    'port': port,
    'username': username,
    'code': code,
    'mainPath': mainPath,
    'subPath': subPath,
    'mainUrl': mainUrl,
    'subUrl': subUrl,
    'hdInGrid': hdInGrid,
    'cloudFallback': cloudFallback,
    'nightMode': nightMode.name,
    'nightPreset': nightPreset.name,
    'motion': motion.toJson(),
  };

  // Settings saved before brands existed have no 'brand' and load as EZVIZ.
  factory CameraConfig.fromJson(Map<String, dynamic> json) {
    return CameraConfig(
      id: json['id'] as String,
      name: json['name'] as String? ?? 'Camera',
      brand: CameraBrand.parse(json['brand'] as String?),
      serial: json['serial'] as String? ?? '',
      host: json['host'] as String? ?? '',
      port: json['port'] as int? ?? 554,
      username: json['username'] as String? ?? 'admin',
      code: json['code'] as String? ?? '',
      mainPath: json['mainPath'] as String? ?? defaultMainPath,
      subPath: json['subPath'] as String? ?? defaultSubPath,
      mainUrl: json['mainUrl'] as String? ?? '',
      subUrl: json['subUrl'] as String? ?? '',
      hdInGrid: json['hdInGrid'] as bool? ?? false,
      cloudFallback: json['cloudFallback'] as bool? ?? true,
      nightMode: NightMode.parse(json['nightMode'] as String?),
      nightPreset: NightPreset.parse(json['nightPreset'] as String?),
      motion: MotionSettings.fromJson((json['motion'] as Map?)?.cast<String, dynamic>()),
    );
  }
}
