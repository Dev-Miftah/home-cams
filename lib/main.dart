import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/app_folders.dart';
import 'services/platform.dart';
import 'services/settings_store.dart';
import 'services/window_frame.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await AppFolders.init();
  final app = AppController(SettingsStore());

  if (PlatformInfo.hasWindow) {
    await windowManager.ensureInitialized();
    await windowManager.setTitle('Home Cams');
    await windowManager.setMinimumSize(const Size(640, 420));
    // The close button quits through the same path as ⌘Q (see below), so the
    // players are stopped before the window goes away.
    await windowManager.setPreventClose(true);
    windowManager.addListener(_QuitOnClose(app));
    if (PlatformInfo.isWindows) await WindowFrame.restoreAndTrack();
  }

  await app.init();
  runApp(HomeCamsApp(app: app));
  AppLifecycleListener(
    // Quit (⌘Q, closing the window) waits for every player to stop first.
    onExitRequested: () async {
      await app.shutdown();
      return AppExitResponse.exit;
    },
    // A phone may freeze or end the app at any time in the background.
    onHide: PlatformInfo.isMobile ? app.pause : null,
    onShow: PlatformInfo.isMobile ? app.resume : null,
  );
}

class _QuitOnClose with WindowListener {
  _QuitOnClose(this.app);
  final AppController app;

  @override
  Future<void> onWindowClose() async {
    await app.shutdown();
    await windowManager.destroy();
  }
}
