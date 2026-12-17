// End-to-end checks on macOS: login, playback, night detection + filter, HD,
// auto-reconnect, LAN⇄cloud switching, motion zones, adding and discovering
// cameras. Easiest: run tools/fake-camera/run_integration.py, which starts the
// fake camera and plays the "camera trouble" on cue. By hand:
//
//   flutter test integration_test -d macos \
//     --dart-define=CAM_HOST=192.168.1.50 --dart-define=CAM_CODE=ABCDEF
//
// Optional defines: CAM_PORT, NIGHT_MAIN/NIGHT_SUB (paths of a greyscale
// "night" stream), CAM_DAY_MAIN/CAM_DAY_SUB (colour stream), RECONNECT_TEST,
// LAN_PORT, CLOUD_URL, MOTION_PATH, EXPECT_PERSON, ONVIF.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:home_cams/app.dart';
import 'package:home_cams/core/camera_brand.dart';
import 'package:home_cams/core/camera_config.dart';
import 'package:home_cams/core/ir_detector.dart';
import 'package:home_cams/core/motion.dart';
import 'package:home_cams/core/night_filter.dart';
import 'package:home_cams/core/sound.dart';
import 'package:home_cams/services/app_folders.dart';
import 'package:home_cams/services/camera_stream.dart';
import 'package:home_cams/services/ezviz_cloud.dart';
import 'package:home_cams/services/motion_store.dart';
import 'package:home_cams/services/platform.dart';
import 'package:home_cams/services/rtsp_probe.dart';
import 'package:home_cams/services/settings_store.dart';
import 'package:home_cams/services/sound_service.dart';
import 'package:home_cams/state/app_controller.dart';
import 'package:home_cams/ui/camera_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:image/image.dart' as img;
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

const _host = String.fromEnvironment('CAM_HOST');
const _port = int.fromEnvironment('CAM_PORT', defaultValue: 554);
const _code = String.fromEnvironment('CAM_CODE');
const _dayMain = String.fromEnvironment('CAM_DAY_MAIN');
const _daySub = String.fromEnvironment('CAM_DAY_SUB');
const _reconnect = bool.fromEnvironment('RECONNECT_TEST');
// Port where a second test server appears/disappears to play "this Wi-Fi".
const _lanPort = int.fromEnvironment('LAN_PORT');
// A real EZVIZ cloud link (HLS) to check the player end to end.
const _cloudUrl = String.fromEnvironment('CLOUD_URL');
const _nightMain = String.fromEnvironment('NIGHT_MAIN', defaultValue: CameraConfig.defaultMainPath);
const _nightSub = String.fromEnvironment('NIGHT_SUB', defaultValue: CameraConfig.defaultSubPath);
// The motion stream shows real people, so Apple Vision should label them.
const _expectPerson = bool.fromEnvironment('EXPECT_PERSON');
// The fake camera also answers ONVIF discovery.
const _onvif = bool.fromEnvironment('ONVIF');
// Stream path with people walking across (for the motion test).
const _motionPath = String.fromEnvironment('MOTION_PATH');
// A stream with an audio track that has a loud beep every 8 s (fake camera's "sound").
const _soundPath = String.fromEnvironment('SOUND_PATH');

// Desktops: a known window size. Phones have the screen they have.
Future<void> _window([Size? size]) async {
  if (!PlatformInfo.hasWindow) return;
  await windowManager.ensureInitialized();
  if (size != null) await windowManager.setSize(size);
}

Future<void> _waitFor(bool Function() ok, Duration timeout, String what) async {
  final end = DateTime.now().add(timeout);
  while (!ok()) {
    if (DateTime.now().isAfter(end)) throw TestFailure('Timed out waiting for: $what');
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
}

double _contrast(Uint8List bgra) {
  var sum = 0.0, sq = 0.0, n = 0;
  for (var i = 0; i + 2 < bgra.length; i += 4 * 7) {
    final y = 0.114 * bgra[i] + 0.587 * bgra[i + 1] + 0.299 * bgra[i + 2];
    sum += y;
    sq += y * y;
    n++;
  }
  final mean = sum / n;
  return math.sqrt(sq / n - mean * mean);
}

Future<String> _saveJpeg(CameraStream s, String name) async {
  final bytes = await s.player.screenshot(format: 'image/jpeg');
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(bytes!);
  return file.path;
}

// Markers on stdout let a test harness react (and make the run easy to read).
// ignore: avoid_print
void _mark(String m) => print('@@ $m');

final _screen = GlobalKey();

// What the user actually sees: the video texture as composited by Flutter,
// including the night shader that mpv applies while rendering.
Future<(Uint8List, String)> _captureScreen(String name) async {
  final boundary = _screen.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(png);
  // Swap to BGRA order so _contrast/IrDetector read it the same way as mpv frames.
  for (var i = 0; i + 2 < rgba.length; i += 4) {
    final r = rgba[i];
    rgba[i] = rgba[i + 2];
    rgba[i + 2] = r;
  }
  return (rgba, file.path);
}

// Keeps the test away from the real saved settings.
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

Future<String> _saveWidget(GlobalKey key, String name) async {
  final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage();
  final png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  final file = File('${Directory.systemTemp.path}/$name');
  await file.writeAsBytes(png);
  return file.path;
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Keep frames flowing like the real app; media_kit finishes setup after a frame.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  MediaKit.ensureInitialized();
  setUpAll(AppFolders.init);

  final night = CameraConfig(
    id: 'night',
    name: 'Night cam',
    host: _host,
    port: _port,
    code: _code,
    mainPath: _nightMain,
    subPath: _nightSub,
  );

  testWidgets('live pipeline', (tester) async {
    expect(_host, isNotEmpty, reason: 'pass --dart-define=CAM_HOST=…');

    // ── Login check ──
    expect(await RtspProbe.check(night), ProbeStatus.ok);
    expect(await RtspProbe.check(night.copyWith(code: 'WRONGX')), ProbeStatus.wrongCode);
    expect(await RtspProbe.check(night.copyWith(subPath: '/nope')), ProbeStatus.pathNotFound);
    _mark('probe ok');

    // ── Grid stream: live, IR detected, filter on ──
    final ir = IrSignal();
    final grid = CameraStream(night, hd: false, ir: ir, detectIr: true);
    final sw = Stopwatch()..start();
    grid.player.stream.log.listen((l) => _mark('mpv ${l.level} ${l.prefix}: ${l.text.trim()}'));
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: _screen,
            // 16:9 and no wider than the screen: black bars would hide the filter's effect.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: CameraVideo(stream: grid),
              ),
            ),
          ),
        ),
      ),
    );
    await grid.start().timeout(const Duration(seconds: 20));
    await _waitFor(() => grid.isLive, const Duration(seconds: 20), 'grid live');
    _mark('grid live after ${sw.elapsedMilliseconds} ms');
    await _waitFor(() => ir.value, const Duration(seconds: 12), 'IR night view detected');
    await _waitFor(() => grid.nightActive, const Duration(seconds: 2), 'night filter applied');
    await Future<void>.delayed(const Duration(seconds: 2));
    final (filtered, filteredPath) = await _captureScreen('hc_screen_filtered.png');
    _mark('on-screen filtered: $filteredPath');
    _mark('mpv screenshot (filtered?): ${await _saveJpeg(grid, 'hc_night_shot.jpg')}');

    await grid.updateConfig(night.copyWith(nightMode: NightMode.off));
    expect(grid.nightActive, isFalse);
    await Future<void>.delayed(const Duration(seconds: 2));
    final (raw, rawPath) = await _captureScreen('hc_screen_raw.png');
    _mark('on-screen raw: $rawPath');
    final cRaw = _contrast(raw), cFiltered = _contrast(filtered);
    _mark('on-screen contrast raw=${cRaw.toStringAsFixed(1)} filtered=${cFiltered.toStringAsFixed(1)}');
    // media_kit's mpv for the iOS simulator is built without OpenGL, so it draws in
    // software, which has no GLSL shaders; real iPhones render with OpenGL ES.
    if (!Directory.systemTemp.path.contains('/CoreSimulator/')) {
      expect(cFiltered, greaterThan(cRaw * 1.2), reason: 'night shader should clearly add contrast');
    }
    await grid.updateConfig(night);
    expect(grid.status, StreamStatus.live, reason: 'filter changes must not restart the stream');

    // ── HD stream ──
    final hd = CameraStream(night, hd: true, ir: ir, withAudio: true);
    await hd.start().timeout(const Duration(seconds: 20));
    await _waitFor(() => hd.isLive, const Duration(seconds: 20), 'HD live');
    await _waitFor(() => (hd.player.state.width ?? 0) > 0, const Duration(seconds: 5), 'HD size');
    final stats = await hd.stats();
    _mark('HD ${stats.width}x${stats.height} fps=${stats.fps} decoder=${stats.decoder} night=${hd.nightActive}');
    expect(hd.nightActive, isTrue, reason: 'HD view follows the shared IR signal');
    hd.dispose();

    // ── Daylight colour stream: no filter ──
    if (_dayMain.isNotEmpty) {
      final dayIr = IrSignal();
      final day = CameraStream(
        night.copyWith(mainPath: _dayMain, subPath: _daySub),
        hd: false,
        ir: dayIr,
        detectIr: true,
      );
      await day.start().timeout(const Duration(seconds: 20));
      await _waitFor(() => day.isLive, const Duration(seconds: 20), 'day live');
      await Future<void>.delayed(const Duration(seconds: 4));
      _mark('day ir=${dayIr.value} nightActive=${day.nightActive}');
      expect(dayIr.value, isFalse);
      expect(day.nightActive, isFalse);
      day.dispose();
    }

    // ── Auto-reconnect ──
    if (_reconnect) {
      final log = <String>[];
      void track() => log.add('${grid.status.name}${grid.message == null ? '' : ' (${grid.message})'}');
      grid.addListener(track);

      _mark('READY_FOR_FREEZE');
      await _waitFor(() => grid.status == StreamStatus.reconnecting, const Duration(seconds: 40), 'freeze detected');
      _mark('SAW_RECONNECTING ${grid.message}');
      await _waitFor(() => grid.isLive, const Duration(seconds: 90), 'recovered after freeze');
      _mark('RECOVERED_FREEZE');

      await Future<void>.delayed(const Duration(seconds: 2));
      _mark('READY_FOR_KILL');
      await _waitFor(() => grid.status == StreamStatus.reconnecting, const Duration(seconds: 30), 'drop detected');
      _mark('SAW_DROP ${grid.message}');
      await _waitFor(() => grid.isLive, const Duration(seconds: 90), 'recovered after drop');
      _mark('RECOVERED_DROP');
      _mark('status log: ${log.join(' → ')}');
      grid.removeListener(track);
    }

    grid.dispose();
    ir.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(minutes: 6)));

  testWidgets('full app: grid, full view, snapshot, settings', (tester) async {
    await _window(const Size(1280, 780));
    final app = AppController(
      _MemoryStore([
        CameraConfig(
          id: 'a',
          name: 'Gate',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _nightMain,
          subPath: _nightSub,
        ),
        CameraConfig(
          id: 'b',
          name: 'Side Path',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _dayMain.isEmpty ? CameraConfig.defaultMainPath : _dayMain,
          subPath: _daySub.isEmpty ? CameraConfig.defaultSubPath : _daySub,
        ),
      ]),
    );
    await app.init();
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: HomeCamsApp(app: app),
      ),
    );

    await _waitFor(
      () => app.cameras.every((c) => app.gridStream(c.id).isLive),
      const Duration(seconds: 25),
      'both tiles live',
    );
    final live = Stopwatch()..start();
    await _waitFor(() => app.gridStream('a').nightActive, const Duration(seconds: 10), 'night filter on the IR camera');
    _mark('night filter on after ${live.elapsedMilliseconds} ms');
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(app.gridStream('b').nightActive, isFalse, reason: 'colour camera keeps the filter off');
    _mark('ui grid: ${await _saveWidget(root, 'hc_ui_grid.png')}');

    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await _waitFor(() => app.focusStream?.isLive ?? false, const Duration(seconds: 20), 'full view HD live');
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    await tester.pump();
    _mark('ui focus: ${await _saveWidget(root, 'hc_ui_focus.png')}');

    if (PlatformInfo.isMobile) {
      // Phones put snapshots in the Gallery / Photos, outside the app's reach.
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      await _waitFor(
        () {
          tester.binding.scheduleFrame();
          return find.textContaining('Snapshot saved to').evaluate().isNotEmpty;
        },
        const Duration(seconds: 10),
        'snapshot saved',
      );
      _mark('snapshot: saved to the gallery');
    } else {
      final pictures = Directory(AppFolders.snapshots);
      final before = pictures.existsSync() ? pictures.listSync().map((e) => e.path).toSet() : <String>{};
      await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
      File? shot;
      await _waitFor(
        () {
          if (!pictures.existsSync()) return false;
          final fresh = pictures.listSync().whereType<File>().where((f) => !before.contains(f.path));
          if (fresh.isEmpty || fresh.first.lengthSync() == 0) return false;
          shot = fresh.first;
          return true;
        },
        const Duration(seconds: 10),
        'snapshot file',
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final decoded = img.decodeJpg(shot!.readAsBytesSync())!;
      _mark('snapshot: ${shot!.path} ${decoded.width}x${decoded.height}');
      expect(decoded.width, greaterThanOrEqualTo(1200), reason: 'snapshot should be native HD width');
      shot!.deleteSync(); // a test picture; don't leave it in the user's Pictures folder
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _waitFor(() => app.focusedId == null, const Duration(seconds: 3), 'back to grid');
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byTooltip('Settings (${PlatformInfo.mod},)'));
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await tester.pump();
    _mark('ui settings: ${await _saveWidget(root, 'hc_ui_settings.png')}');

    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('HD grid falls back to the small stream when the camera keeps dropping it', (tester) async {
    if (!_reconnect) return;
    await _window();
    final app = AppController(
      _MemoryStore([
        CameraConfig(
          id: 'h',
          name: 'HD tile',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _dayMain.isEmpty ? CameraConfig.defaultMainPath : _dayMain,
          subPath: _daySub.isEmpty ? CameraConfig.defaultSubPath : _daySub,
          hdInGrid: true,
        ),
      ]),
      MotionStore(await Directory.systemTemp.createTemp('hc_hd')),
    );
    await app.init();
    await tester.pumpWidget(RepaintBoundary(child: HomeCamsApp(app: app)));
    // Drop 1: the picture freezes (the camera stops sending but keeps the connection).
    await _waitFor(() => app.gridStream('h').isLive, const Duration(seconds: 40), 'HD tile live');
    expect(app.gridStream('h').hd, isTrue);
    _mark('READY_FOR_FREEZE');
    await _waitFor(() => !app.gridStream('h').isLive, const Duration(seconds: 20), 'freeze noticed');
    _mark('SAW_RECONNECTING freeze');
    expect(app.hdPaused('h'), isFalse, reason: 'one drop is not enough');
    // Drop 2: the camera closes the stream.
    await _waitFor(() => app.gridStream('h').isLive, const Duration(seconds: 40), 'HD tile live again');
    expect(app.gridStream('h').hd, isTrue);
    _mark('READY_FOR_CUT');
    await _waitFor(() => app.hdPaused('h'), const Duration(seconds: 15), 'HD paused after a freeze and a cut');
    await _waitFor(
      () => app.gridStream('h').isLive && !app.gridStream('h').hd,
      const Duration(seconds: 40),
      'small stream live in the tile',
    );
    expect(app.camera('h').hdInGrid, isTrue, reason: 'the saved setting is left alone');
    _mark('hd fallback: tile plays the small stream after a freeze and a cut');
    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 4)));

  testWidgets('sound detection: a loud sound shows SOUND and saves a picture', (tester) async {
    if (_soundPath.isEmpty) return;
    await _window();
    final pictures = await Directory.systemTemp.createTemp('hc_sound');
    final app = AppController(
      _MemoryStore([
        CameraConfig(
          id: 's',
          name: 'Yard',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _soundPath,
          subPath: _soundPath,
          sound: const SoundSettings(enabled: true),
        ),
      ]),
      MotionStore(pictures),
    );
    await app.init();
    await tester.pumpWidget(RepaintBoundary(child: HomeCamsApp(app: app)));
    await _waitFor(() => app.gridStream('s').isLive, const Duration(seconds: 25), 'sound camera live');
    await _waitFor(() => app.soundListening('s'), const Duration(seconds: 15), 'listening for sound');
    final sw = Stopwatch()..start();
    await _waitFor(() => app.eventsVersion.value > 0, const Duration(seconds: 40), 'a sound event');
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('SOUND'), findsOneWidget, reason: 'badge on the tile');
    await _waitFor(
      () => pictures.listSync(recursive: true).whereType<File>().isNotEmpty,
      const Duration(seconds: 5),
      'saved picture',
    );
    final saved = await app.motionStore.list();
    expect(saved.first.label, 'Sound');
    _mark('sound: detected after ${sw.elapsedMilliseconds} ms, picture ${saved.first.file.path.split('/').last}');
    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('sound detection through the cloud uses the tile stream\'s own sound', (tester) async {
    if (_soundPath.isEmpty) return;
    // Stand-in for EZVIZ's API, handing out the fake camera's stream with sound.
    final cloud = EzvizCloud(
      appKey: 'k',
      appSecret: 's',
      post: (url, form) async => url.path.endsWith('token/get')
          ? {
              'code': '200',
              'data': {
                'accessToken': 'T',
                'expireTime': DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
              },
            }
          : {
              'code': '200',
              'data': {'url': 'rtsp://admin:$_code@$_host:$_port$_soundPath'},
            },
    );
    // Its "home" address doesn't answer, so it plays through the cloud.
    final cam = CameraConfig(
      id: 'c',
      name: 'Far cam',
      serial: 'BETEST',
      host: _host,
      port: 18599,
      code: _code,
      sound: const SoundSettings(enabled: true),
    );
    final stream = CameraStream(cam, hd: false, ir: IrSignal(), cloud: () => cloud);
    await tester.pumpWidget(MaterialApp(home: CameraVideo(stream: stream)));
    await stream.start();
    await _waitFor(
      () => stream.isLive && stream.source == StreamSource.cloud,
      const Duration(seconds: 25),
      'live via cloud',
    );
    final heard = <double>[];
    final sounds = SoundService(cameras: () => [cam], gridStream: (_) => stream, onSound: (_, db) => heard.add(db));
    sounds.start();
    await _waitFor(() => sounds.listening('c'), const Duration(seconds: 25), 'listening through the cloud stream');
    final sw = Stopwatch()..start();
    await _waitFor(() => heard.isNotEmpty, const Duration(seconds: 40), 'the beep heard through the cloud stream');
    _mark('cloud sound: detected after ${sw.elapsedMilliseconds} ms at ${heard.first.toStringAsFixed(0)} dBFS');

    final pipes = Directory.systemTemp.listSync().where((e) => e.path.contains('hc_tap_')).toList();
    expect(pipes.every((e) => FileStat.statSync(e.path).type == FileSystemEntityType.pipe), isTrue);
    await sounds.dispose(); // stops listening (and the tap) for good
    await Future<void>.delayed(const Duration(seconds: 2));
    expect(
      Directory.systemTemp.listSync().where((e) => e.path.contains('hc_tap_')),
      isEmpty,
      reason: 'no pipe, and never a leftover file, once listening stops',
    );
    // Turning the tap off restarts the cloud stream once (sound output is set when it opens).
    await _waitFor(() => stream.isLive, const Duration(seconds: 25), 'video back without the tap');
    stream.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('stop and start a camera; full-view settings panel and sound', (tester) async {
    if (_soundPath.isEmpty) return;
    await _window(const Size(1400, 820));
    final app = AppController(
      _MemoryStore([
        CameraConfig(
          id: 'p',
          name: 'Porch',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _soundPath,
          subPath: _soundPath,
          volume: 0, // no beeps from the speakers during tests
        ),
      ]),
      MotionStore(await Directory.systemTemp.createTemp('hc_stop')),
    );
    await app.init();
    await tester.pumpWidget(RepaintBoundary(child: HomeCamsApp(app: app)));
    await _waitFor(() => app.gridStream('p').isLive, const Duration(seconds: 25), 'camera live');

    await app.setStopped('p', true);
    await _waitFor(() => app.gridStream('p').status == StreamStatus.idle, const Duration(seconds: 5), 'stopped');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Porch is stopped'), findsOneWidget);
    expect(app.camera('p').stopped, isTrue, reason: 'remembered in the settings');
    await tester.tap(find.text('Start'));
    await _waitFor(() => app.gridStream('p').isLive, const Duration(seconds: 25), 'live again after Start');
    _mark('stop/start: stopped and started again');

    app.openFocus('p');
    await tester.pump(const Duration(milliseconds: 400));
    app.toggleCameraPanel();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Camera settings'), findsOneWidget, reason: 'panel beside the picture');
    expect(find.text('Sound detection'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.cameraPanel, isFalse, reason: 'Esc closes the panel first');
    expect(app.focusedId, 'p', reason: 'and keeps the full view open');

    expect(app.soundOn, isFalse, reason: 'full view opens muted');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.soundOn, isTrue);
    expect(
      tester.getTopLeft(PlatformInfo.isMobile ? find.byTooltip('All cameras') : find.text('All cameras')).dy,
      lessThan(60 + tester.view.padding.top / tester.view.devicePixelRatio),
      reason: 'the volume slider must not stretch the top bar down to the middle',
    );
    await Future<void>.delayed(const Duration(seconds: 3));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pump(const Duration(milliseconds: 300));
    expect(app.soundOn, isFalse);
    _mark('full view: settings panel and sound on/off work');
    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('switches between this Wi-Fi and EZVIZ cloud by itself', (tester) async {
    if (_lanPort == 0) return;
    CameraStream.lanRecheckTicks = 2; // check for the LAN every 4 s instead of 60 s

    // Stand-in for EZVIZ's API: logs in and hands out a "cloud" link, which here
    // is the colour test stream so the two sources are easy to tell apart.
    var linkRequests = 0;
    final cloud = EzvizCloud(
      appKey: 'k',
      appSecret: 's',
      post: (url, form) async => url.path.endsWith('token/get')
          ? {
              'code': '200',
              'data': {
                'accessToken': 'T',
                'expireTime': DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch,
              },
            }
          : {
              'code': '200',
              'data': {
                'url': 'rtsp://admin:$_code@$_host:$_port${_daySub.isEmpty ? CameraConfig.defaultSubPath : _daySub}',
                'n': ++linkRequests,
              },
            },
    );
    final cam = CameraConfig(id: 'r', name: 'Roaming cam', serial: 'BETEST', host: _host, port: _lanPort, code: _code);
    final ir = IrSignal();
    final stream = CameraStream(cam, hd: false, ir: ir, cloud: () => cloud);
    final log = <String>[];
    stream.addListener(() {
      final entry = '${stream.status.name}/${stream.source.label}';
      if (log.isEmpty || log.last != entry) log.add(entry);
    });
    await tester.pumpWidget(MaterialApp(home: CameraVideo(stream: stream)));
    await stream.start().timeout(const Duration(seconds: 20));

    await _waitFor(
      () => stream.isLive && stream.source == StreamSource.cloud,
      const Duration(seconds: 20),
      'live via cloud',
    );
    _mark('away from home: live via ${stream.source.label}');

    _mark('READY_FOR_LAN');
    await _waitFor(
      () => stream.isLive && stream.source == StreamSource.lan,
      const Duration(seconds: 30),
      'switched to LAN',
    );
    _mark('camera appeared on Wi-Fi: live via ${stream.source.label}');

    _mark('READY_FOR_LAN_DOWN');
    await _waitFor(
      () => stream.source == StreamSource.cloud && stream.isLive,
      const Duration(seconds: 40),
      'fell back to cloud',
    );
    _mark('camera left Wi-Fi: live via ${stream.source.label}');
    _mark('source log: ${log.join(' → ')} (cloud link requests: $linkRequests)');

    stream.dispose();
    ir.dispose();
    CameraStream.lanRecheckTicks = 30;
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('plays a real EZVIZ cloud (HLS) link', (tester) async {
    if (_cloudUrl.isEmpty) return;
    final cloud = EzvizCloud(
      appKey: 'k',
      appSecret: 's',
      post: (url, form) async => url.path.endsWith('token/get')
          ? {
              'code': '200',
              'data': {
                'accessToken': 'T',
                'expireTime': DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch,
              },
            }
          : {
              'code': '200',
              'data': {'url': _cloudUrl},
            },
    );
    const cam = CameraConfig(id: 'c', name: 'Cloud cam', serial: 'AB1234567');
    final ir = IrSignal();
    final stream = CameraStream(cam, hd: false, ir: ir, detectIr: true, cloud: () => cloud);
    stream.player.stream.log.listen((l) => _mark('mpv ${l.level} ${l.prefix}: ${l.text.trim()}'));
    await tester.pumpWidget(MaterialApp(home: CameraVideo(stream: stream)));
    final sw = Stopwatch()..start();
    await stream.start().timeout(const Duration(seconds: 20));
    await _waitFor(() => stream.isLive, const Duration(seconds: 30), 'cloud stream live');
    _mark('cloud live via ${stream.source.label} after ${sw.elapsedMilliseconds} ms');
    await Future<void>.delayed(const Duration(seconds: 12));
    final stats = await stream.stats();
    _mark('cloud ${stats.width}x${stats.height} fps=${stats.fps} status=${stream.status.name} ir=${ir.value}');
    expect(stream.isLive, isTrue, reason: 'still playing after 12 s');
    stream.dispose();
    ir.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('motion zone: people crossing are saved and labelled', (tester) async {
    if (_motionPath.isEmpty) return;
    await _window(const Size(1280, 780));
    final pictures = await Directory.systemTemp.createTemp('hc_motion');
    final app = AppController(
      _MemoryStore([
        CameraConfig(
          id: 'm',
          name: 'Road',
          host: _host,
          port: _port,
          code: _code,
          mainPath: _motionPath,
          subPath: _motionPath,
          motion: const MotionSettings(
            enabled: true,
            zones: [MotionZone(id: 'road', kind: ZoneKind.crossing, left: 0, top: 0.05, right: 1, bottom: 0.6)],
          ),
        ),
      ]),
      MotionStore(pictures),
    );
    await app.init();
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: HomeCamsApp(app: app),
      ),
    );
    await _waitFor(() => app.gridStream('m').isLive, const Duration(seconds: 25), 'motion camera live');
    final sw = Stopwatch()..start();
    await _waitFor(() => app.eventsVersion.value > 0, const Duration(seconds: 40), 'motion picture saved');
    final saved = await app.motionStore.list();
    _mark(
      'motion: first picture after ${sw.elapsedMilliseconds} ms, label=${saved.first.label}, file=${saved.first.file.path}',
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('PERSON').evaluate().isNotEmpty || find.text('MOTION').evaluate().isNotEmpty,
      isTrue,
      reason: 'badge on the tile',
    );
    _mark('ui motion grid: ${await _saveWidget(root, 'hc_ui_motion_grid.png')}');
    if (_expectPerson) expect(saved.first.label, 'Person', reason: 'Apple Vision should see the walkers');

    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await _waitFor(() => app.focusStream?.isLive ?? false, const Duration(seconds: 20), 'full view live');
    await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await tester.pump();
    expect(app.editingZones, isTrue);
    await _waitFor(() => app.motionPreview.value.isNotEmpty, const Duration(seconds: 12), 'live preview boxes');
    await tester.pump(const Duration(milliseconds: 100));
    _mark('preview: ${app.motionPreview.value.length} moving object(s) shown');
    _mark('ui zone editor: ${await _saveWidget(root, 'hc_ui_zones.png')}');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(app.editingZones, isFalse, reason: 'Esc leaves zone editing first');

    await Future<void>.delayed(const Duration(seconds: 6));
    final later = await app.motionStore.list();
    _mark('motion: ${later.length} pictures in ~10 s (labels ${later.map((e) => e.label).toSet()})');
    expect(later.length, lessThan(5), reason: 'at most one picture per 5 s per camera');

    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 3)));

  testWidgets('first run: welcome screen, add an "Other" camera by address, it plays', (tester) async {
    if (_host.isEmpty) return;
    await _window(const Size(1280, 780));
    final app = AppController(_MemoryStore([]), MotionStore(await Directory.systemTemp.createTemp('hc_first')));
    await app.init();
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: HomeCamsApp(app: app),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Welcome to Home Cams'), findsOneWidget);
    _mark('ui welcome: ${await _saveWidget(root, 'hc_ui_welcome.png')}');

    await tester.tap(find.text('Add a camera'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(CameraBrand.other.label));
    await tester.pump(const Duration(milliseconds: 600));
    expect(app.cameras.single.brand, CameraBrand.other);

    Finder fieldFor(String label) => find.descendant(
      of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first,
      matching: find.byType(TextField),
    );
    await tester.enterText(fieldFor('HD stream address'), 'rtsp://$_host:$_port$_nightMain');
    await tester.enterText(fieldFor('Grid stream address (optional)'), 'rtsp://$_host:$_port$_nightSub');
    await tester.enterText(fieldFor('Username'), 'admin');
    await tester.enterText(fieldFor('Password'), _code);
    // A phone's on-screen keyboard can push Save out of view.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 400));
    _mark('ui settings (other camera): ${await _saveWidget(root, 'hc_ui_settings_other.png')}');
    expect(app.cameras.single.mainUrl, 'rtsp://$_host:$_port$_nightMain');

    final id = app.cameras.single.id;
    await _waitFor(() => app.gridStream(id).isLive, const Duration(seconds: 20), 'typed camera live');
    _mark('first-run camera live via ${app.gridStream(id).source.label}');
    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('find cameras: the ONVIF camera is discovered, logged in and added', (tester) async {
    if (!_onvif) return;
    await _window(const Size(1280, 780));
    final app = AppController(_MemoryStore([]), MotionStore(await Directory.systemTemp.createTemp('hc_find')));
    await app.init();
    final root = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: root,
        child: HomeCamsApp(app: app),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Find cameras on my network'));
    final title = find.textContaining('Fake Camera');
    await _waitFor(
      () {
        tester.binding.scheduleFrame();
        return title.evaluate().isNotEmpty;
      },
      const Duration(seconds: 25),
      'fake ONVIF camera listed',
    );
    await _waitFor(
      () =>
          find.text('Search again').evaluate().isNotEmpty &&
          tester.widget<TextButton>(find.widgetWithText(TextButton, 'Search again')).onPressed != null,
      const Duration(seconds: 25),
      'search finished',
    );
    await tester.pump(const Duration(milliseconds: 200));
    _mark('ui find cameras: ${await _saveWidget(root, 'hc_ui_find.png')}');

    final row = find.ancestor(of: title, matching: find.byType(ListTile)).first;
    await tester.tap(find.descendant(of: row, matching: find.text('Add')));
    await tester.pump(const Duration(milliseconds: 500));
    final passwordField = find.descendant(of: find.byType(AlertDialog).last, matching: find.byType(TextField)).last;
    await tester.enterText(passwordField, _code);
    await tester.tap(find.text('Add camera'));
    await _waitFor(() => app.cameras.isNotEmpty, const Duration(seconds: 15), 'camera added from ONVIF');
    final cam = app.cameras.single;
    _mark('onvif added: brand=${cam.brand.name} main=${cam.mainUrl} sub=${cam.subUrl}');
    await _waitFor(() => app.gridStream(cam.id).isLive, const Duration(seconds: 20), 'discovered camera live');
    app.dispose();
    await Future<void>.delayed(const Duration(seconds: 1));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
