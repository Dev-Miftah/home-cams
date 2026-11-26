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

  final app = AppController(SettingsStore());
  await app.init();
  runApp(HomeCamsApp(app: app));
}
