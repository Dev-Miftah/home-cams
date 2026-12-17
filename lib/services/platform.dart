import 'dart:io';

import 'package:flutter/services.dart';

// What the platform the app runs on can do, in one place, so the UI and the
// services don't each repeat their own Platform checks.
abstract final class PlatformInfo {
  static final bool isMacOS = Platform.isMacOS;
  static final bool isWindows = Platform.isWindows;
  static final bool isAndroid = Platform.isAndroid;
  static final bool isIOS = Platform.isIOS;

  // A resizable window of our own (window_manager): title, full screen, on top, close → quit.
  static final bool hasWindow = isMacOS || isWindows;
  static final bool hasMenuBar = isMacOS;
  static final bool canRevealFolders = isMacOS || isWindows;
  // Phones and tablets: touch first, and the OS may freeze the app in the background.
  static final bool isMobile = isAndroid || isIOS;
  // Without Apple's multicast entitlement (paid accounts only), iOS can't send ONVIF or SADP probes.
  static final bool supportsMulticast = !isIOS;
  // Apple Vision on Apple platforms, the bundled model elsewhere.
  static final bool hasVision = isMacOS || isIOS;

  static const _system = MethodChannel('home_cams/system');
  static int _multicastUsers = 0;

  // Android's Wi-Fi drops multicast (ONVIF and EZVIZ discovery replies) unless an
  // app holds a lock while it listens.
  static Future<T> withMulticast<T>(Future<T> Function() run) async {
    if (!isAndroid) return run();
    if (_multicastUsers++ == 0) await _setMulticast(true);
    try {
      return await run();
    } finally {
      if (--_multicastUsers == 0) await _setMulticast(false);
    }
  }

  static Future<void> _setMulticast(bool on) async {
    try {
      await _system.invokeMethod<bool>('multicast', {'on': on});
    } on Object {
      // Discovery still finds what answers directly.
    }
  }

  static String get device => switch (Platform.operatingSystem) {
    'macos' => 'Mac',
    'windows' => 'PC',
    'ios' => 'iPhone',
    _ => 'phone',
  };

  static String get fileBrowser => isWindows ? 'File Explorer' : 'Finder';

  // The shortcut modifier as shown in tooltips and lists: ⌘ on a Mac, Ctrl elsewhere.
  static String get mod => isMacOS ? '⌘' : 'Ctrl+';
}
