import 'package:flutter/material.dart';

import '../../services/camera_stream.dart';
import '../theme.dart';

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.stream});

  final CameraStream stream;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (stream.status) {
      StreamStatus.live => (AppColors.live, 'LIVE'),
      StreamStatus.connecting => (AppColors.warn, 'Connecting'),
      StreamStatus.reconnecting => (AppColors.warn, 'Reconnecting'),
      StreamStatus.failed => (AppColors.error, 'Offline'),
      StreamStatus.idle => (AppColors.textDim, 'Not set up'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Dot(color: color, pulse: stream.status == StreamStatus.live),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: AppColors.text,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: stream.status == StreamStatus.live ? 0.8 : 0.2,
            ),
          ),
          if (stream.status == StreamStatus.live && stream.source != StreamSource.none) ...[
            const SizedBox(width: 6),
            Tooltip(
              message: stream.source == StreamSource.lan
                  ? 'Direct from the camera on this Wi-Fi'
                  : 'Through EZVIZ cloud (camera is not on this Wi-Fi)',
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: (stream.source == StreamSource.lan ? AppColors.accent : AppColors.warn).withValues(
                    alpha: 0.18,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  stream.source.label.toUpperCase(),
                  style: TextStyle(
                    color: stream.source == StreamSource.lan ? AppColors.accent : AppColors.warn,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Dot extends StatefulWidget {
  const _Dot({required this.color, required this.pulse});
  final Color color;
  final bool pulse;

  @override
  State<_Dot> createState() => _DotState();
}

class _DotState extends State<_Dot> with SingleTickerProviderStateMixin {
  late final _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _Dot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.pulse && !_anim.isAnimating) {
      _anim.repeat(reverse: true);
    } else if (!widget.pulse) {
      _anim.stop();
      _anim.value = 1;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween(begin: 0.45, end: 1.0).animate(_anim),
      child: Container(
        width: 7,
        height: 7,
        decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
      ),
    );
  }
}

class NightChip extends StatelessWidget {
  const NightChip({super.key, required this.stream, this.onTap});

  final CameraStream stream;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cfg = stream.config;
    final active = stream.nightActive;
    final label = active ? 'Night · ${cfg.nightPreset.label}' : 'Night ${cfg.nightMode.label}';
    return Tooltip(
      message: 'Night filter: ${cfg.nightMode.label} (N to change)',
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: active ? AppColors.night.withValues(alpha: 0.22) : Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: active ? AppColors.night.withValues(alpha: 0.5) : Colors.transparent),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.nightlight_round, size: 12, color: active ? AppColors.night : AppColors.textDim),
                const SizedBox(width: 5),
                Text(
                  label,
                  style: TextStyle(
                    color: active ? AppColors.night : AppColors.textDim,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
