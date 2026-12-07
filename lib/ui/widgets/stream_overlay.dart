import 'package:flutter/material.dart';

import '../../core/camera_brand.dart';
import '../../services/camera_stream.dart';
import '../theme.dart';

// Shown over the video whenever it isn't live: spinner while connecting,
// a clear reason plus actions when something is wrong.
class StreamOverlay extends StatelessWidget {
  const StreamOverlay({
    super.key,
    required this.stream,
    required this.onRetry,
    required this.onSettings,
    required this.onStart,
  });

  final CameraStream stream;
  final VoidCallback onRetry;
  final VoidCallback onSettings;
  final VoidCallback onStart; // for a camera the user stopped

  @override
  Widget build(BuildContext context) {
    final status = stream.status;
    if (status == StreamStatus.live) return const SizedBox.shrink();

    final Widget content = switch (status) {
      StreamStatus.idle when stream.config.stopped => _Message(
        icon: Icons.pause_circle_outline_rounded,
        title: '${stream.config.name} is stopped',
        subtitle: 'No video, motion or sound detection, and no network use until you start it.',
        actions: [
          FilledButton.icon(
            onPressed: onStart,
            icon: const Icon(Icons.play_arrow_rounded, size: 18),
            label: const Text('Start'),
          ),
        ],
      ),
      StreamStatus.idle => _Message(
        icon: Icons.videocam_outlined,
        title: '${stream.config.name} isn\'t set up yet',
        subtitle: switch (stream.config.brand) {
          CameraBrand.ezviz =>
            'Add its verification code to find it on this Wi-Fi, or EZVIZ cloud keys to watch it from anywhere.',
          CameraBrand.other => 'Add its stream address in Settings.',
          _ => 'Add its IP address and login in Settings.',
        },
        actions: [FilledButton(onPressed: onSettings, child: const Text('Set up'))],
      ),
      StreamStatus.failed => _Message(
        icon: Icons.error_outline,
        iconColor: AppColors.error,
        title: stream.message ?? 'Camera offline',
        subtitle: 'Check the camera settings, then try again.',
        actions: [
          OutlinedButton(onPressed: onSettings, child: const Text('Settings')),
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
      _ => _Connecting(stream: stream, onSettings: onSettings),
    };

    return ColoredBox(
      color: Colors.black.withValues(alpha: 0.55),
      child: Center(child: content),
    );
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting({required this.stream, required this.onSettings});
  final CameraStream stream;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final reconnecting = stream.status == StreamStatus.reconnecting;
    final rtspOff = stream.message?.contains('RTSP') ?? false;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)),
          const SizedBox(height: 12),
          Text(
            reconnecting ? 'Reconnecting…' : 'Connecting…',
            style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
          ),
          if (stream.message != null) ...[
            const SizedBox(height: 4),
            Text(
              stream.message!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textDim, fontSize: 12),
            ),
          ],
          if (rtspOff) ...[
            const SizedBox(height: 10),
            TextButton(onPressed: onSettings, child: const Text('How to turn on RTSP')),
          ],
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.actions,
    this.iconColor,
  });

  final IconData icon;
  final Color? iconColor;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 30, color: iconColor ?? AppColors.textDim),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textDim, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Wrap(spacing: 8, children: actions),
        ],
      ),
    );
  }
}
