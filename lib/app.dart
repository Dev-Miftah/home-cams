import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import 'services/platform.dart';
import 'state/app_controller.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

class HomeCamsApp extends StatelessWidget {
  HomeCamsApp({super.key, required this.app});

  final AppController app;
  final _navigator = GlobalKey<NavigatorState>();

  void _settings() {
    final context = _navigator.currentContext;
    // Already in settings (or another pushed page): nothing to open.
    if (context == null || (_navigator.currentState?.canPop() ?? true)) return;
    HomeScreen.openSettings(context, app);
  }

  void _showCamera(int index) {
    if (index >= app.cameras.length) return;
    final cam = app.cameras[index];
    _navigator.currentState?.popUntil((r) => r.isFirst);
    if (app.canPlay(cam)) app.openFocus(cam.id);
  }

  @override
  Widget build(BuildContext context) {
    final home = MaterialApp(
      navigatorKey: _navigator,
      title: 'Home Cams',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: HomeScreen(app: app),
    );
    if (!PlatformInfo.hasMenuBar) return home;
    return ListenableBuilder(
      listenable: app,
      builder: (context, child) => PlatformMenuBar(
        menus: [
          PlatformMenu(
            label: 'Home Cams',
            menus: [
              const PlatformMenuItemGroup(
                members: [PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.about)],
              ),
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(
                    label: 'Settings…',
                    shortcut: const SingleActivator(LogicalKeyboardKey.comma, meta: true),
                    onSelected: _settings,
                  ),
                ],
              ),
              const PlatformMenuItemGroup(
                members: [
                  PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hide),
                  PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.hideOtherApplications),
                  PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.showAllApplications),
                ],
              ),
              const PlatformMenuItemGroup(members: [PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit)]),
            ],
          ),
          PlatformMenu(
            label: 'View',
            menus: [
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(
                    label: 'All Cameras',
                    shortcut: const SingleActivator(LogicalKeyboardKey.digit0, meta: true),
                    onSelected: () {
                      _navigator.currentState?.popUntil((r) => r.isFirst);
                      app.closeFocus();
                    },
                  ),
                  for (var i = 0; i < app.cameras.length; i++)
                    PlatformMenuItem(
                      label: app.cameras[i].name,
                      shortcut: i < 9
                          ? SingleActivator(LogicalKeyboardKey(LogicalKeyboardKey.digit1.keyId + i), meta: true)
                          : null,
                      onSelected: () => _showCamera(i),
                    ),
                ],
              ),
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(label: 'Cycle Night Filter', onSelected: () => app.cycleNightMode(app.focusedId)),
                  PlatformMenuItem(label: 'Reconnect', onSelected: () => app.retry(app.focusedId)),
                ],
              ),
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(
                    label: app.prefs.alwaysOnTop ? 'Stop Keeping on Top' : 'Keep on Top',
                    onSelected: app.toggleAlwaysOnTop,
                  ),
                  PlatformMenuItem(
                    label: 'Toggle Full Screen',
                    shortcut: const SingleActivator(LogicalKeyboardKey.keyF, meta: true, control: true),
                    onSelected: () async => windowManager.setFullScreen(!await windowManager.isFullScreen()),
                  ),
                ],
              ),
            ],
          ),
          const PlatformMenu(
            label: 'Window',
            menus: [
              PlatformMenuItemGroup(
                members: [
                  PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.minimizeWindow),
                  PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.zoomWindow),
                ],
              ),
            ],
          ),
        ],
        child: child!,
      ),
      child: home,
    );
  }
}
