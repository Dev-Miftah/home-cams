import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'platform.dart';

// Where pictures go.
// - macOS: ~/Pictures/Home Cams. Inside the sandbox HOME is the app container,
//   whose Pictures entry is a system link to the real ~/Pictures; paths shown to
//   the user are translated back to the real location.
// - Windows: %USERPROFILE%\Pictures\Home Cams.
// - iOS: the app's Documents, which the Files app shows under On My iPhone.
// - Android: the app's own storage, browsed in Events. Snapshots go to the
//   Gallery on phones instead (SnapshotService).
abstract final class AppFolders {
  static const _channel = MethodChannel('home_cams/system');

  static String? _phoneRoot;

  // Phones only: their folders come from the OS asynchronously. Desktops know theirs at once.
  static Future<void> init() async {
    if (Platform.isIOS) {
      _phoneRoot = (await getApplicationDocumentsDirectory()).path;
    } else if (Platform.isAndroid) {
      _phoneRoot = '${(await getApplicationSupportDirectory()).path}/Home Cams';
    }
  }

  static String get _root =>
      _phoneRoot ??
      (Platform.isWindows
          ? '${Platform.environment['USERPROFILE'] ?? ''}\\Pictures\\Home Cams'
          : '$_home/Pictures/Home Cams');

  static String get _home => Platform.environment['HOME'] ?? '';

  static String get _realHome {
    final i = _home.indexOf('/Library/Containers/');
    return i > 0 ? _home.substring(0, i) : _home;
  }

  static String get snapshots => _root;
  static String get motion => '$_root${Platform.pathSeparator}Motion';

  // As the user would find it: a folder path on desktops, where the Files app or Gallery shows it on phones.
  static String get snapshotsLabel => switch (Platform.operatingSystem) {
    'macos' || 'windows' => 'Pictures › Home Cams',
    'ios' => 'Photos',
    _ => 'the Home Cams album in the Gallery',
  };

  // iOS only lets an app put photos into an album with full read access to the
  // library; add-only access is enough without one, so iOS saves to Recents.
  static String? get photoAlbum => Platform.isAndroid ? 'Home Cams' : null;

  static String get motionLabel => switch (Platform.operatingSystem) {
    'macos' || 'windows' => 'Pictures › Home Cams › Motion',
    'ios' => 'Files › On My iPhone › Home Cams › Motion',
    _ => 'the app’s storage',
  };

  static String shown(String path) =>
      Platform.isMacOS && path.startsWith(_home) ? _realHome + path.substring(_home.length) : path;

  static Future<void> openUrl(String url) async {
    if (Platform.isMacOS) {
      await _channel.invokeMethod<bool>('openUrl', {'url': url});
    } else {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  static Future<void> reveal(String path) async {
    if (!PlatformInfo.canRevealFolders) return;
    await Directory(path).create(recursive: true);
    if (Platform.isWindows) {
      await Process.start('explorer', [path], mode: ProcessStartMode.detached);
    } else {
      await _channel.invokeMethod<bool>('reveal', {'path': shown(path)});
    }
  }
}
