// Makes the screenshots used in README.md and docs/ from demo cameras: CC0
// photos served by tools/fake-camera on 127.0.0.1. Run it through
//
//   python3 tools/fake-camera/make_screenshots.py
//
// which builds the demo streams, starts the fake camera and copies the
// pictures to docs/images. Without --dart-define=SHOTS=true every test here
// returns at once, so a plain `flutter test integration_test` skips them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:home_cams/app.dart';
import 'package:home_cams/core/camera_brand.dart';
import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/core/motion.dart';
import 'package:home_cams/core/night_filter.dart';
import 'package:home_cams/services/motion_store.dart';
import 'package:home_cams/services/platform.dart';
import 'package:home_cams/services/settings_store.dart';
import 'package:home_cams/state/app_controller.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

const _shots = bool.fromEnvironment('SHOTS');
const _base = String.fromEnvironment('DEMO_URL', defaultValue: 'rtsp://127.0.0.1:18555');
const _windowSize = Size(1280, 800);
// Phone shots (make_screenshots.py --device android): the touch layout, captured at 2x.
const _phone = bool.fromEnvironment('PHONE');

class _MemoryStore extends SettingsStore {
  _MemoryStore(this._cameras);
  List<CameraConfig> _cameras;
  AppPrefs _prefs = const AppPrefs(keepAwake: false);

  @override
  Future<List<CameraConfig>> loadCameras() async => _cameras;
  @override
  Future<void> saveCameras(List<CameraConfig> cameras) async => _cameras = cameras;
  @override
  Future<AppPrefs> loadPrefs() async => _prefs;
  @override
  Future<void> savePrefs(AppPrefs prefs) async => _prefs = prefs;
}

Future<void> _waitFor(bool Function() ok, Duration timeout, String what) async {
  final end = DateTime.now().add(timeout);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out waiting for: $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

Future<void> _settle(WidgetTester tester, [int ms = 800]) async {
  await Future<void>.delayed(Duration(milliseconds: ms));
  await tester.pump();
}

// The full view hides its controls until the mouse moves.
Future<void> _hover(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: const Offset(600, 380));
  await mouse.moveTo(const Offset(640, 400));
  await _settle(tester, 500);
  await mouse.removePointer();
}

final _root = GlobalKey();

Future<void> _shot(String name) async {
  final boundary = _root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: _phone ? 2 : 1);
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  final file = File('${Directory.systemTemp.path}/shot_$name.png');
  await file.writeAsBytes(png);
  // ignore: avoid_print
  print('@@ shot $name ${file.path}');
}

Future<AppController> _start(WidgetTester tester, List<CameraConfig> cameras) async {
  if (!_phone) {
    await windowManager.ensureInitialized();
    await windowManager.setSize(_windowSize);
  }
  final app = AppController(_MemoryStore(cameras), MotionStore(await Directory.systemTemp.createTemp('hc_shots')));
  await app.init();
  await tester.pumpWidget(
    RepaintBoundary(
      key: _root,
      child: HomeCamsApp(app: app),
    ),
  );
  await _settle(tester);
  return app;
}

Future<void> _stop(AppController app) async {
  app.dispose();
  await Future<void>.delayed(const Duration(seconds: 1));
}

// Served by the fake camera, so every demo camera is reachable and the app
// never goes looking for it on the real network.
CameraConfig _demo(String id, String name, String stream) => CameraConfig(
  id: id,
  name: name,
  brand: CameraBrand.other,
  mainUrl: '$_base/${stream}_main',
  subUrl: '$_base/${stream}_sub',
  username: 'admin',
  code: 'TESTCD',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  MediaKit.ensureInitialized();

  testWidgets('welcome screen and brand picker', (tester) async {
    if (!_shots || _phone) return;
    final app = await _start(tester, []);
    await _shot('welcome');
    await tester.tap(find.text('Add a camera'));
    await _settle(tester);
    await _shot('add-camera');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester, 300);
    await _stop(app);
  });

  testWidgets('settings', (tester) async {
    if (!_shots || _phone) return;
    // No passwords: these cameras are never contacted, they only fill the form.
    final app = await _start(tester, [
      CameraConfig.create(CameraBrand.hikvision, 'Front Door').copyWith(host: '192.168.1.64'),
      CameraConfig.create(CameraBrand.reolink, 'Garage').copyWith(host: '192.168.1.70'),
      CameraConfig.create(CameraBrand.tapo, 'Garden').copyWith(host: '192.168.1.80'),
    ]);
    await tester.tap(find.byTooltip('Settings (${PlatformInfo.mod},)'));
    await _settle(tester, 1200);
    await _shot('settings');
    await _stop(app);
  });

  testWidgets('live demo cameras', (tester) async {
    if (!_shots || _phone) return;
    final app = await _start(tester, [
      _demo('drive', 'Driveway', 'driveway'),
      _demo('porch', 'Front Porch', 'porch'),
      _demo('yard', 'Backyard', 'backyard'),
      _demo('street', 'Street', 'street'),
    ]);
    await _waitFor(
      () => app.cameras.every((c) => app.gridStream(c.id).isLive),
      const Duration(seconds: 40),
      'all live',
    );
    await _waitFor(() => app.gridStream('yard').nightActive, const Duration(seconds: 15), 'night filter on Backyard');
    await _settle(tester, 2500);
    await _shot('grid');

    Future<void> open(String id) async {
      app.openFocus(id);
      await _waitFor(() => app.focusStream?.isLive ?? false, const Duration(seconds: 25), 'full view of $id');
      await _settle(tester, 2500);
    }

    await open('porch');
    await _hover(tester);
    await _shot('full-view');

    // Same picture with the filter off and on; the script joins them into one before/after image.
    await open('yard');
    await app.updateCamera(app.camera('yard').copyWith(nightMode: NightMode.off));
    await _settle(tester, 1500);
    await _shot('night-off');
    await app.updateCamera(app.camera('yard').copyWith(nightMode: NightMode.on, nightPreset: NightPreset.strong));
    await _settle(tester, 1500);
    await _shot('night-on');

    await open('street');
    await app.updateMotion(
      'street',
      const MotionSettings(
        enabled: true,
        zones: [
          MotionZone(id: 'walk', kind: ZoneKind.crossing, left: 0.26, top: 0.54, right: 0.40, bottom: 0.86),
          MotionZone(id: 'porches', kind: ZoneKind.area, left: 0.43, top: 0.34, right: 0.60, bottom: 0.62),
        ],
      ),
    );
    app.toggleZoneEditing();
    await _settle(tester, 2000);
    await _shot('motion-zones');

    app.closeFocus();
    await _settle(tester, 300);
    await _stop(app);
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('phone', (tester) async {
    if (!_shots || !_phone) return;
    final app = await _start(tester, [
      _demo('drive', 'Driveway', 'driveway'),
      _demo('porch', 'Front Porch', 'porch'),
      _demo('yard', 'Backyard', 'backyard'),
      _demo('street', 'Street', 'street'),
    ]);
    await _waitFor(
      () => app.cameras.take(3).every((c) => app.gridStream(c.id).isLive),
      const Duration(seconds: 40),
      'first cameras live',
    );
    // Nice to have in the picture, but an emulator can be too slow to spot night vision in time.
    try {
      await _waitFor(() => app.gridStream('yard').nightActive, const Duration(seconds: 20), 'night filter on Backyard');
    } on TestFailure {
      // ignore: avoid_print
      print('night filter not on yet');
    }
    await _settle(tester, 2500);
    await _shot('phone-list');

    app.openFocus('porch');
    await _waitFor(() => app.focusStream?.isLive ?? false, const Duration(seconds: 25), 'full view');
    // Past the 3 s auto-hide, so the tap brings the controls back rather than hiding them.
    await _settle(tester, 3500);
    await tester.tapAt(tester.getCenter(find.byType(MaterialApp)));
    await _settle(tester, 600);
    await _shot('phone-full-view');

    app.toggleCameraPanel();
    await _settle(tester, 1200);
    await _shot('phone-settings');

    app.toggleCameraPanel();
    app.closeFocus();
    await _settle(tester, 300);
    await _stop(app);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
