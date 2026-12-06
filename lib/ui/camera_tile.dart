import 'package:flutter/material.dart';
import 'package:media_kit_video/media_kit_video.dart';

import '../services/camera_stream.dart';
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
                  CameraVideo(stream: stream),
                  StreamOverlay(
                    stream: stream,
                    onRetry: () => widget.app.retry(widget.cameraId),
                    onSettings: widget.onSettings,
                  ),
                  _TopBar(
                    index: widget.index,
                    stream: stream,
                    playable: playable,
                    badge: MotionBadge(event: widget.app.eventFor(widget.cameraId)),
                    onNight: () => widget.app.cycleNightMode(widget.cameraId),
                  ),
                  if (playable)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: AnimatedOpacity(
                        opacity: _hover ? 1 : 0,
                        duration: const Duration(milliseconds: 160),
                        child: _HoverActions(
                          onRetry: () => widget.app.retry(widget.cameraId),
                          onExpand: () => widget.app.openFocus(widget.cameraId),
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
  });
  final int index;
  final CameraStream stream;
  final bool playable;
  final Widget badge;
  final VoidCallback onNight;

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
            badge,
            const Spacer(),
            if (playable) NightChip(stream: stream, onTap: onNight),
          ],
        ),
      ),
    );
  }
}

class _HoverActions extends StatelessWidget {
  const _HoverActions({required this.onRetry, required this.onExpand});
  final VoidCallback onRetry;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Reconnect (R)',
            iconSize: 18,
            color: AppColors.text,
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            tooltip: 'Open full view',
            iconSize: 18,
            color: AppColors.text,
            onPressed: onExpand,
            icon: const Icon(Icons.open_in_full_rounded),
          ),
        ],
      ),
    );
  }
}
