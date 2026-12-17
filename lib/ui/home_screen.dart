import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:window_manager/window_manager.dart';

import '../services/platform.dart';
import '../services/snapshot_service.dart';
import '../state/app_controller.dart';
import 'camera_setup.dart';
import 'camera_tile.dart';
import 'events_screen.dart';
import 'focus_view.dart';
import 'settings_screen.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.app});
  final AppController app;

  static Future<void> openSettings(BuildContext context, AppController app, {String? focusCameraId}) {
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (_, _, _) => SettingsScreen(app: app, focusCameraId: focusCameraId),
        transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  // From the welcome screen: pick a brand, then fill in the details in Settings.
  static Future<void> addCamera(BuildContext context, AppController app) async {
    final id = await addCameraFlow(context, app);
    if (id != null && context.mounted) await openSettings(context, app, focusCameraId: id);
  }

  static Future<void> findCameras(BuildContext context, AppController app) async {
    final id = await showFindCameras(context, app);
    if (id != null && context.mounted) await openSettings(context, app, focusCameraId: id);
  }

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WindowListener {
  final _focusNode = FocusNode(debugLabel: 'home');
  // One per camera: while switching cameras the old and new full views cross-fade,
  // and both are in the tree for a moment.
  final _videoKeys = <String, GlobalKey>{};
  GlobalKey _videoKey(String id) => _videoKeys.putIfAbsent(id, () => GlobalKey(debugLabel: 'focus-video-$id'));
  bool _fullScreen = false;

  AppController get app => widget.app;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
    if (PlatformInfo.hasWindow) {
      windowManager.addListener(this);
      windowManager.isFullScreen().then((v) => mounted ? setState(() => _fullScreen = v) : null);
    }
  }

  @override
  void dispose() {
    if (PlatformInfo.hasWindow) windowManager.removeListener(this);
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _focusNode.dispose();
    super.dispose();
  }

  @override
  void onWindowEnterFullScreen() => setState(() => _fullScreen = true);

  @override
  void onWindowLeaveFullScreen() => setState(() => _fullScreen = false);

  Future<void> _toggleFullScreen() async {
    if (PlatformInfo.hasWindow) return windowManager.setFullScreen(!_fullScreen);
    setState(() => _fullScreen = !_fullScreen);
  }

  // Phones: the status and navigation bars hide (until a swipe from the edge) in
  // full screen, and while a camera fills a screen held sideways.
  bool _barsHidden = false;
  void _syncSystemBars(bool hide) {
    if (!PlatformInfo.isMobile || hide == _barsHidden) return;
    _barsHidden = hide;
    SystemChrome.setEnabledSystemUIMode(hide ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
  }

  void _openSettings() => HomeScreen.openSettings(context, app);

  void _openEvents() => EventsScreen.open(context, app);

  Future<void> _snapshot() async {
    final id = app.focusedId;
    if (id == null) return;
    final boundary = _videoKey(id).currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return;
    final messenger = ScaffoldMessenger.of(context);
    final shown = app.displayStreamFor(id).isLive ? app.displayStreamFor(id) : app.gridStream(id);
    if (!shown.isLive) {
      messenger.showSnackBar(
        const SnackBar(duration: Duration(seconds: 2), content: Text('No picture yet, wait for the video')),
      );
      return;
    }
    try {
      final path = await SnapshotService.save(
        boundary: boundary,
        cameraName: shown.config.name,
        videoWidth: shown.player.state.width,
      );
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(path == null ? 'Could not save snapshot' : 'Snapshot saved to ${SnapshotService.folderLabel}'),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not save snapshot: $e')));
    }
  }

  // ── Keyboard ──

  // Shortcuts are read at app level, not through the focus tree: when a clicked
  // button disappears (Start on a stopped camera, Try again) focus falls back to
  // the window and a Focus-based handler would stop hearing keys. They're ignored
  // while another screen or dialog is on top.
  bool _onHardwareKey(KeyEvent event) {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    return _onKey(event) == KeyEventResult.handled;
  }

  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final keys = HardwareKeyboard.instance;
    // macOS opens Settings from its menu bar (⌘,); elsewhere there's no menu bar to do it.
    if (!PlatformInfo.hasMenuBar && keys.isControlPressed && event.logicalKey == LogicalKeyboardKey.comma) {
      _openSettings();
      return KeyEventResult.handled;
    }
    if (keys.isMetaPressed || keys.isControlPressed || keys.isAltPressed) return KeyEventResult.ignored;

    // Typing in a text field (camera name, password in the settings panel) isn't a shortcut.
    final typing = FocusManager.instance.primaryFocus?.context?.findAncestorStateOfType<EditableTextState>();
    if (typing != null) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final focused = app.focusedId;
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
      LogicalKeyboardKey.digit6,
      LogicalKeyboardKey.digit7,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
    ];
    final digit = digits.indexOf(key);
    if (digit >= 0 && digit < app.cameras.length) {
      final cam = app.cameras[digit];
      if (app.canPlay(cam) || cam.stopped) app.openFocus(cam.id);
      return KeyEventResult.handled;
    }

    switch (key) {
      case LogicalKeyboardKey.escape:
        if (app.cameraPanel) {
          app.toggleCameraPanel();
        } else if (app.editingZones) {
          app.toggleZoneEditing();
        } else if (focused != null) {
          app.closeFocus();
        } else if (_fullScreen) {
          _toggleFullScreen();
        } else {
          return KeyEventResult.ignored;
        }
      case LogicalKeyboardKey.keyF:
        _toggleFullScreen();
      case LogicalKeyboardKey.keyN:
        app.cycleNightMode(focused);
      case LogicalKeyboardKey.keyR:
        app.retry(focused);
      case LogicalKeyboardKey.keyT:
        app.toggleAlwaysOnTop();
      case LogicalKeyboardKey.keyS when focused != null:
        _snapshot();
      case LogicalKeyboardKey.keyM when focused != null:
        app.toggleSound();
      case LogicalKeyboardKey.keyI when focused != null:
        app.toggleStats();
      case LogicalKeyboardKey.keyZ when focused != null:
        app.toggleZoneEditing();
      case LogicalKeyboardKey.keyE:
        _openEvents();
      case LogicalKeyboardKey.keyP when focused != null:
        app.setStopped(focused, !app.camera(focused).stopped);
      case LogicalKeyboardKey.arrowLeft when focused != null:
        app.focusStep(-1);
      case LogicalKeyboardKey.arrowRight when focused != null:
        app.focusStep(1);
      default:
        return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // Android's back button and gesture: step back like Esc; from the grid the app
  // goes to the background (and pauses) instead of ending mid-stream.
  void _onBack() {
    if (app.cameraPanel) {
      app.toggleCameraPanel();
    } else if (app.editingZones) {
      app.toggleZoneEditing();
    } else if (app.focusedId != null) {
      app.closeFocus();
    } else {
      const MethodChannel('home_cams/system').invokeMethod<bool>('background');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !PlatformInfo.isAndroid,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Focus(
        focusNode: _focusNode,
        autofocus: true,
        child: Scaffold(
          body: ListenableBuilder(
            listenable: app,
            builder: (context, _) {
              final focusedId = app.focusedId;
              final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;
              _syncSystemBars(_fullScreen || (focusedId != null && landscape));
              return Stack(
                fit: StackFit.expand,
                children: [
                  Offstage(
                    offstage: focusedId != null,
                    child: SafeArea(
                      child: Column(
                        children: [
                          _Toolbar(
                            app: app,
                            fullScreen: _fullScreen,
                            onToggleFullScreen: _toggleFullScreen,
                            onSettings: _openSettings,
                            onEvents: _openEvents,
                          ),
                          Expanded(
                            child: _Grid(app: app, onSettings: _openSettings),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: focusedId == null
                        ? const SizedBox.shrink()
                        : FocusView(
                            key: ValueKey(focusedId),
                            app: app,
                            cameraId: focusedId,
                            fullScreen: _fullScreen,
                            onToggleFullScreen: _toggleFullScreen,
                            onSnapshot: _snapshot,
                            onSettings: _openSettings,
                            captureKey: _videoKey(focusedId),
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.app,
    required this.fullScreen,
    required this.onToggleFullScreen,
    required this.onSettings,
    required this.onEvents,
  });

  final AppController app;
  final bool fullScreen;
  final VoidCallback onToggleFullScreen;
  final VoidCallback onSettings;
  final VoidCallback onEvents;

  @override
  Widget build(BuildContext context) {
    final pinned = app.prefs.alwaysOnTop;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 10, 0),
      child: Row(
        children: [
          const Icon(Icons.videocam_rounded, size: 18, color: AppColors.accent),
          const SizedBox(width: 8),
          const Text(
            'Home Cams',
            style: TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(width: 12),
          if (app.scanning)
            Expanded(
              child: Row(
                children: [
                  const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: ValueListenableBuilder(
                      valueListenable: app.scanProgress,
                      builder: (_, p, _) => Text(
                        'Looking for cameras… ${(p * 100).round()}%',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: AppColors.textDim, fontSize: 12),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            const Spacer(),
          IconButton(
            tooltip: 'Motion events (E)',
            onPressed: onEvents,
            icon: const Icon(Icons.photo_library_outlined, size: 19),
            color: AppColors.textDim,
          ),
          IconButton(
            tooltip: 'Night filter for all cameras (N)',
            onPressed: () => app.cycleNightMode(),
            icon: const Icon(Icons.nightlight_round, size: 19),
            color: AppColors.textDim,
          ),
          if (PlatformInfo.hasWindow)
            IconButton(
              tooltip: pinned ? 'Stop keeping on top (T)' : 'Keep window on top (T)',
              onPressed: app.toggleAlwaysOnTop,
              icon: Icon(pinned ? Icons.push_pin : Icons.push_pin_outlined, size: 19),
              color: pinned ? AppColors.accent : AppColors.textDim,
            ),
          IconButton(
            tooltip: fullScreen ? 'Exit full screen (F)' : 'Full screen (F)',
            onPressed: onToggleFullScreen,
            icon: Icon(fullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded, size: 21),
            color: AppColors.textDim,
          ),
          IconButton(
            tooltip: 'Settings (${PlatformInfo.mod},)',
            onPressed: onSettings,
            icon: const Icon(Icons.settings_outlined, size: 19),
            color: AppColors.textDim,
          ),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.app, required this.onSettings});
  final AppController app;
  final VoidCallback onSettings;

  static const _gap = 12.0;
  static const _pad = 14.0;

  @override
  Widget build(BuildContext context) {
    final cams = app.cameras;
    if (cams.isEmpty) return _Welcome(app: app);
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < compactWidth) return _PhoneList(app: app);
        final (cols, tile) = gridLayout(cams.length, box.maxWidth - _pad * 2, box.maxHeight - _pad * 2, _gap);
        final rows = <Widget>[];
        for (var start = 0; start < cams.length; start += cols) {
          final end = (start + cols).clamp(0, cams.length);
          rows.add(
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = start; i < end; i++) ...[
                  if (i > start) const SizedBox(width: _gap),
                  _DraggableTile(
                    key: ValueKey('drag-${cams[i].id}'),
                    app: app,
                    cameraId: cams[i].id,
                    index: i,
                    size: tile,
                    child: CameraTile(
                      key: ValueKey(cams[i].id),
                      app: app,
                      cameraId: cams[i].id,
                      index: i + 1,
                      onSettings: () => HomeScreen.openSettings(context, app, focusCameraId: cams[i].id),
                    ),
                  ),
                ],
              ],
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.all(_pad),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var r = 0; r < rows.length; r++) ...[if (r > 0) const SizedBox(height: _gap), rows[r]],
              ],
            ),
          ),
        );
      },
    );
  }
}

// Phones held upright: one camera per row at full width, scrolling. Hold a tile
// to drag it to another place.
class _PhoneList extends StatelessWidget {
  const _PhoneList({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    final cams = app.cameras;
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: cams.length,
      buildDefaultDragHandles: false,
      onReorderItem: (from, to) => app.moveCameraTo(cams[from].id, to),
      proxyDecorator: (child, _, _) => Material(color: Colors.transparent, elevation: 8, child: child),
      itemBuilder: (context, i) => ReorderableDelayedDragStartListener(
        key: ValueKey('drag-${cams[i].id}'),
        index: i,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: CameraTile(
              key: ValueKey(cams[i].id),
              app: app,
              cameraId: cams[i].id,
              index: i + 1,
              onSettings: () => HomeScreen.openSettings(context, app, focusCameraId: cams[i].id),
            ),
          ),
        ),
      ),
    );
  }
}

// Narrower than this, the grid becomes a scrolling list (phones held upright).
const compactWidth = 600.0;

// Drag a tile onto another tile's place to change the order; a plain click still opens it.
// On touch screens the drag starts with a long press, so a tap still opens the camera.
class _DraggableTile extends StatelessWidget {
  const _DraggableTile({
    super.key,
    required this.app,
    required this.cameraId,
    required this.index,
    required this.size,
    required this.child,
  });
  final AppController app;
  final String cameraId;
  final int index;
  final Size size;
  final Widget child;

  static Widget _draggable({
    required String data,
    required Widget feedback,
    required Widget childWhenDragging,
    required Widget child,
  }) => PlatformInfo.isMobile
      ? LongPressDraggable<String>(data: data, feedback: feedback, childWhenDragging: childWhenDragging, child: child)
      : Draggable<String>(data: data, feedback: feedback, childWhenDragging: childWhenDragging, child: child);

  @override
  Widget build(BuildContext context) {
    final name = app.camera(cameraId).name;
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) => d.data != cameraId,
      onAcceptWithDetails: (d) => app.moveCameraTo(d.data, index),
      builder: (context, candidates, _) => SizedBox(
        width: size.width,
        height: size.height,
        child: _draggable(
          data: cameraId,
          feedback: Material(
            color: Colors.transparent,
            child: Container(
              width: size.width * 0.4,
              height: size.height * 0.4,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surfaceHigh.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.accent),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18)],
              ),
              child: Text(
                name,
                style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
              ),
            ),
          ),
          childWhenDragging: Opacity(opacity: 0.3, child: child),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            foregroundDecoration: candidates.isEmpty
                ? null
                : BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.accent, width: 3),
                  ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// Tries every column count and keeps the one with the biggest 16:9 tiles.
(int, Size) gridLayout(int n, double width, double height, double gap) {
  const ratio = 16 / 9;
  var best = (1, Size.zero);
  for (var cols = 1; cols <= n; cols++) {
    final rows = (n / cols).ceil();
    final cellW = (width - gap * (cols - 1)) / cols;
    final cellH = (height - gap * (rows - 1)) / rows;
    if (cellW <= 0 || cellH <= 0) continue;
    final tile = cellW / cellH > ratio ? Size(cellH * ratio, cellH) : Size(cellW, cellW / ratio);
    if (tile.width > best.$2.width) best = (cols, tile);
  }
  return best;
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.videocam_rounded, size: 44, color: AppColors.accent),
            const SizedBox(height: 14),
            const Text(
              'Welcome to Home Cams',
              style: TextStyle(color: AppColors.text, fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              'Watch your IP cameras live on your ${PlatformInfo.device}: EZVIZ, Hikvision, Dahua, Imou, Reolink, '
              'Tapo or any camera with RTSP. Everything stays on your network.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textDim, fontSize: 13.5, height: 1.4),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: () => HomeScreen.addCamera(context, app),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add a camera'),
                ),
                OutlinedButton.icon(
                  onPressed: () => HomeScreen.findCameras(context, app),
                  icon: const Icon(Icons.wifi_find_rounded, size: 18),
                  label: const Text('Find cameras on my network'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
