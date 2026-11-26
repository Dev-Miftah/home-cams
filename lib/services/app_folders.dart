import 'dart:io';

import 'package:flutter/services.dart';

// Where pictures go. Inside the sandbox HOME is the app container, whose
// Pictures entry is a system link to the real ~/Pictures; paths shown to the
// user are translated back to the real location.
abstract final class AppFolders {
  static const _channel = MethodChannel('home_cams/system');

  static String get _home => Platform.environment['HOME'] ?? '';

  static String get _realHome {
    final i = _home.indexOf('/Library/Containers/');
    return i > 0 ? _home.substring(0, i) : _home;
  }

  static String get snapshots => '$_home/Pictures/Home Cams';
  static String get motion => '$_home/Pictures/Home Cams/Motion';

  static String shown(String path) => path.startsWith(_home) ? _realHome + path.substring(_home.length) : path;

  static Future<void> openUrl(String url) => _channel.invokeMethod<bool>('openUrl', {'url': url});

  static Future<void> reveal(String path) async {
    await Directory(path).create(recursive: true);
    await _channel.invokeMethod<bool>('reveal', {'path': shown(path)});
  }
}
