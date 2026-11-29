// RTSP presets per camera family. Paths are the common defaults for each
// brand's firmware; anything unusual can still be edited per camera.
enum CameraBrand {
  ezviz(
    label: 'EZVIZ',
    defaultUser: 'admin',
    mainPath: '/h264/ch1/main/av_stream',
    subPath: '/h264/ch1/sub/av_stream',
    passwordLabel: 'Verification code',
    passwordHint: '6 capital letters on the camera sticker',
    upperCasePassword: true,
    cloud: true,
    guide: 'ezviz',
  ),
  hikvision(
    label: 'Hikvision / Annke',
    defaultUser: 'admin',
    mainPath: '/Streaming/Channels/101',
    subPath: '/Streaming/Channels/102',
    guide: 'hikvision',
  ),
  dahua(
    label: 'Dahua / Imou / Amcrest / Lorex',
    defaultUser: 'admin',
    mainPath: '/cam/realmonitor?channel=1&subtype=0',
    subPath: '/cam/realmonitor?channel=1&subtype=1',
    guide: 'dahua-imou-amcrest',
  ),
  reolink(
    label: 'Reolink',
    defaultUser: 'admin',
    mainPath: '/h264Preview_01_main',
    subPath: '/h264Preview_01_sub',
    guide: 'reolink',
  ),
  tapo(
    label: 'TP-Link Tapo / VIGI',
    defaultUser: '',
    mainPath: '/stream1',
    subPath: '/stream2',
    userHint: 'Camera account name from the Tapo app',
    passwordLabel: 'Camera account password',
    guide: 'tapo',
  ),
  other(
    label: 'Other (any RTSP camera)',
    defaultUser: '',
    mainPath: '',
    subPath: '',
    passwordHint: 'Leave empty if it is in the address',
    guide: 'generic-rtsp',
  );

  const CameraBrand({
    required this.label,
    required this.defaultUser,
    required this.mainPath,
    required this.subPath,
    required this.guide,
    this.passwordLabel = 'Password',
    this.passwordHint = '',
    this.userHint = '',
    this.upperCasePassword = false,
    this.cloud = false,
  });

  final String label;
  final String defaultUser;
  final String mainPath;
  final String subPath;
  final String passwordLabel;
  final String passwordHint;
  final String userHint;
  final bool upperCasePassword;
  final bool cloud; // EZVIZ Open Platform fallback when not on this Wi-Fi
  final String guide; // docs/cameras/<guide>.md

  // "Other" cameras are configured with full RTSP addresses instead of IP + paths.
  bool get usesUrls => this == CameraBrand.other;

  static const repoUrl = 'https://github.com/Dev-Miftah/home-cams';
  String get guideUrl => '$repoUrl/blob/main/docs/cameras/$guide.md';

  static CameraBrand parse(String? v) =>
      CameraBrand.values.firstWhere((b) => b.name == v, orElse: () => CameraBrand.ezviz);

  // Best guess from an ONVIF manufacturer / model string.
  static CameraBrand guess(String text) {
    final t = text.toLowerCase();
    // EZVIZ model names start with "CS-" (e.g. CS-H6c-R105-1L3WF) and often name no maker.
    if (t.contains('ezviz') || RegExp(r'(^|\s)cs-[a-z0-9]').hasMatch(t)) return CameraBrand.ezviz;
    if (t.contains('hikvision') || t.contains('annke') || t.contains('hiwatch')) return CameraBrand.hikvision;
    if (t.contains('dahua') || t.contains('imou') || t.contains('amcrest') || t.contains('lorex')) {
      return CameraBrand.dahua;
    }
    if (t.contains('reolink')) return CameraBrand.reolink;
    if (t.contains('tp-link') || t.contains('tapo') || t.contains('vigi')) return CameraBrand.tapo;
    return CameraBrand.other;
  }
}
