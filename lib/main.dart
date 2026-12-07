import 'dart:ui' show AppExitResponse;

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'services/settings_store.dart';
import 'state/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await windowManager.ensureInitialized();
  await windowManager.setTitle('Home Cams');
  await windowManager.setMinimumSize(const Size(640, 420));
  // The close button quits through the same path as ⌘Q (see below), so the
  // players are stopped before the window goes away.
  await windowManager.setPreventClose(true);
  windowManager.addListener(_QuitOnClose());

  final app = AppController(SettingsStore());
  await app.init();
  runApp(HomeCamsApp(app: app));
  // Quit (⌘Q, closing the window) waits for every player to stop first.
  AppLifecycleListener(
    onExitRequested: () async {
      await app.shutdown();
      return AppExitResponse.exit;
    },
  );
}

class _QuitOnClose with WindowListener {
  @override
  void onWindowClose() => windowManager.destroy();
}
