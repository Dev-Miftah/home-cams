import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../services/camera_stream.dart';
import '../services/platform.dart';
import '../services/snapshot_service.dart';
import '../state/app_controller.dart';
import 'theme.dart';
import 'widgets/motion_badge.dart';
import 'widgets/status_pill.dart';
import 'widgets/stream_overlay.dart';

class CameraTile extends StatefulWidget {
  const CameraTile({
    super.key,
    required this.app,
    required this.cameraId,
    required this.index,
    required this.onSettings,
  });

  final AppController app;
  final String cameraId;
  final int index;
  final VoidCallback onSettings;

  @override
  State<CameraTile> createState() => _CameraTileState();
}

class _CameraTileState extends State<CameraTile> {
  bool _hover = false;
  final _captureKey = GlobalKey();

  Future<void> _snapshot(CameraStream stream) async {
    final boundary = _captureKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !stream.isLive) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await SnapshotService.save(
        boundary: boundary,
        cameraName: stream.config.name,
        videoWidth: stream.player.state.width,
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

  // Touch screens have no hover: the same actions as a sheet.
  void _showActions(CameraStream stream, bool playable) {
    final cfg = stream.config;
    final id = widget.cameraId;
    void run(BuildContext sheet, VoidCallback action) {
      Navigator.of(sheet).pop();
      action();
    }

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                cfg.name,
                style: const TextStyle(color: AppColors.text, fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            if (playable)
              ListTile(
                leading: const Icon(Icons.open_in_full_rounded),
                title: const Text('Open full view'),
                onTap: () => run(sheet, () => widget.app.openFocus(id)),
              ),
            if (stream.isLive)
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: const Text('Save a snapshot'),
                onTap: () => run(sheet, () => _snapshot(stream)),
              ),
            ListTile(
              leading: Icon(cfg.stopped ? Icons.play_arrow_rounded : Icons.pause_rounded),
              title: Text(cfg.stopped ? 'Start camera' : 'Stop camera'),
              onTap: () => run(sheet, () => widget.app.setStopped(id, !cfg.stopped)),
            ),
            if (playable)
              ListTile(
                leading: const Icon(Icons.refresh_rounded),
                title: const Text('Reconnect'),
                onTap: () => run(sheet, () => widget.app.retry(id)),
              ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('Camera settings'),
              onTap: () => run(sheet, widget.onSettings),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stream = widget.app.gridStream(widget.cameraId);
    return ListenableBuilder(
      listenable: stream,
      builder: (context, _) {
        final cfg = stream.config;
        final playable = widget.app.canPlay(cfg);
        return MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          cursor: playable ? SystemMouseCursors.click : MouseCursor.defer,
          child: GestureDetector(
            onTap: playable ? () => widget.app.openFocus(widget.cameraId) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _hover ? AppColors.accent.withValues(alpha: 0.55) : AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    key: _captureKey,
                    child: CameraVideo(stream: stream),
                  ),
                  StreamOverlay(
                    stream: stream,
                    onRetry: () => widget.app.retry(widget.cameraId),
                    onSettings: widget.onSettings,
                    onStart: () => widget.app.setStopped(widget.cameraId, false),
                  ),
                  _TopBar(
                    index: widget.index,
                    stream: stream,
                    playable: playable,
                    badge: MotionBadge(event: widget.app.eventFor(widget.cameraId)),
                    onNight: () => widget.app.cycleNightMode(widget.cameraId),
                    sd: widget.app.hdPaused(widget.cameraId) && cfg.hdInGrid,
                  ),
                  if (PlatformInfo.isMobile)
                    Positioned(
                      right: 4,
                      bottom: 4,
                      child: IconButton(
                        tooltip: 'More',
                        style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.45)),
                        color: AppColors.text,
                        icon: const Icon(Icons.more_vert_rounded, size: 20),
                        onPressed: () => _showActions(stream, playable),
                      ),
                    )
                  else
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: IgnorePointer(
                        ignoring: !_hover,
                        child: AnimatedOpacity(
                          opacity: _hover ? 1 : 0,
                          duration: const Duration(milliseconds: 160),
                          child: _HoverActions(
                            stopped: cfg.stopped,
                            onSnapshot: stream.isLive ? () => _snapshot(stream) : null,
                            onStopStart: () => widget.app.setStopped(widget.cameraId, !cfg.stopped),
                            onSettings: widget.onSettings,
                            onRetry: playable ? () => widget.app.retry(widget.cameraId) : null,
                            onExpand: playable ? () => widget.app.openFocus(widget.cameraId) : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class CameraVideo extends StatelessWidget {
  const CameraVideo({super.key, required this.stream});
  final CameraStream stream;

  @override
  Widget build(BuildContext context) {
    return Video(
      // media_kit's Video keeps watching the player it started with; when a tile
      // switches to a new stream it must get a fresh widget, or it stays black.
      key: ObjectKey(stream.controller),
      controller: stream.controller,
      controls: NoVideoControls,
      // Wakelock is handled app-wide by the "Keep Mac awake" setting; live
      // streams must never pause when the window loses focus.
      wakelock: false,
      pauseUponEnteringBackgroundMode: false,
      filterQuality: FilterQuality.medium,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.index,
    required this.stream,
    required this.playable,
    required this.badge,
    required this.onNight,
    required this.sd,
  });
  final int index;
  final CameraStream stream;
  final bool playable;
  final Widget badge;
  final VoidCallback onNight;
  final bool sd; // HD in the grid is paused for this camera

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.black.withValues(alpha: 0.6), Colors.transparent],
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 20,
              height: 20,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '$index',
                style: const TextStyle(color: AppColors.text, fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                stream.config.name,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: AppColors.text, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            StatusPill(stream: stream),
            if (sd)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Tooltip(
                  message: 'HD kept dropping, so this tile shows the smaller stream for now (see the camera settings)',
                  child: _SdChip(),
                ),
              ),
            badge,
            const Spacer(),
            if (playable) NightChip(stream: stream, onTap: onNight),
          ],
        ),
      ),
    );
  }
}

class _SdChip extends StatelessWidget {
  const _SdChip();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(5),
      border: Border.all(color: AppColors.warn.withValues(alpha: 0.7)),
    ),
    child: const Text(
      'SD',
      style: TextStyle(color: AppColors.warn, fontSize: 10.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
    ),
  );
}

class _HoverActions extends StatelessWidget {
  const _HoverActions({
    required this.stopped,
    required this.onSnapshot,
    required this.onStopStart,
    required this.onSettings,
    required this.onRetry,
    required this.onExpand,
  });
  final bool stopped;
  final VoidCallback? onSnapshot;
  final VoidCallback onStopStart;
  final VoidCallback onSettings;
  final VoidCallback? onRetry;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    Widget button(String tip, IconData icon, VoidCallback? onTap) =>
        IconButton(tooltip: tip, iconSize: 18, color: AppColors.text, onPressed: onTap, icon: Icon(icon));
    return Container(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onSnapshot != null) button('Save a snapshot', Icons.photo_camera_outlined, onSnapshot),
          button(
            stopped ? 'Start camera' : 'Stop camera',
            stopped ? Icons.play_arrow_rounded : Icons.pause_rounded,
            onStopStart,
          ),
          button('Camera settings', Icons.tune_rounded, onSettings),
          if (onRetry != null) button('Reconnect (R)', Icons.refresh_rounded, onRetry),
          if (onExpand != null) button('Open full view', Icons.open_in_full_rounded, onExpand),
        ],
      ),
    );
  }
}
