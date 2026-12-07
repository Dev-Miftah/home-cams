import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/motion_service.dart';
import '../theme.dart';

// Shown on a camera for ~10 s after motion in one of its zones.
class MotionBadge extends StatelessWidget {
  const MotionBadge({super.key, required this.event});
  final ValueListenable<MotionEvent?> event;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MotionEvent?>(
      valueListenable: event,
      builder: (context, e, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: e == null
            ? const SizedBox.shrink()
            : Tooltip(
                key: ValueKey(e.time),
                message: e.path == null ? 'Detected' : 'Picture saved',
                child: Container(
                  margin: const EdgeInsets.only(left: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        e.sound
                            ? Icons.graphic_eq_rounded
                            : (e.person ? Icons.directions_walk_rounded : Icons.motion_photos_on_rounded),
                        size: 12,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        e.sound ? 'SOUND' : (e.person ? 'PERSON' : 'MOTION'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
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
