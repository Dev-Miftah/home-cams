import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/motion.dart';
import '../services/platform.dart';
import 'theme.dart';

const _areaColor = Color(0xFFFF9A3C);
const _crossColor = AppColors.accent;

Color zoneColor(ZoneKind k) => k == ZoneKind.area ? _areaColor : _crossColor;

// Sits exactly over the video picture (same box), so zone coordinates are
// simple fractions of it. In edit mode, drag to draw and × to remove.
class ZoneLayer extends StatefulWidget {
  const ZoneLayer({
    super.key,
    required this.zones,
    required this.editing,
    required this.drawKind,
    required this.onAdd,
    required this.onRemove,
    this.dim = false,
    this.preview,
  });

  final List<MotionZone> zones;
  final bool editing;
  final ZoneKind drawKind;
  final ValueChanged<MotionZone> onAdd;
  final ValueChanged<MotionZone> onRemove;
  final bool dim; // shown faintly while just watching
  // Live boxes around what the detector currently sees moving (while editing).
  final ValueListenable<List<(double, double, double, double)>>? preview;

  @override
  State<ZoneLayer> createState() => _ZoneLayerState();
}

class _ZoneLayerState extends State<ZoneLayer> {
  Offset? _start;
  Offset? _current;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        Offset norm(Offset p) => Offset((p.dx / size.width).clamp(0, 1), (p.dy / size.height).clamp(0, 1));
        final draft = (_start != null && _current != null)
            ? MotionZone.fromCorners('draft', widget.drawKind, _start!.dx, _start!.dy, _current!.dx, _current!.dy)
            : null;

        final layer = Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(
              painter: _ZonePainter([...widget.zones, ?draft], draftId: 'draft', dim: widget.dim && !widget.editing),
            ),
            if (widget.editing && widget.preview != null)
              ValueListenableBuilder<List<(double, double, double, double)>>(
                valueListenable: widget.preview!,
                builder: (_, boxes, _) => CustomPaint(painter: _PreviewPainter(boxes)),
              ),
            if (widget.editing)
              for (final z in widget.zones)
                Positioned(
                  left: (z.right * size.width - _RemoveButton.size / 2).clamp(0, size.width - _RemoveButton.size),
                  top: (z.top * size.height - _RemoveButton.size / 2).clamp(0, size.height - _RemoveButton.size),
                  child: _RemoveButton(color: zoneColor(z.kind), onTap: () => widget.onRemove(z)),
                ),
          ],
        );

        if (!widget.editing) return IgnorePointer(child: layer);
        return MouseRegion(
          cursor: SystemMouseCursors.precise,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) => setState(() {
              _start = norm(d.localPosition);
              _current = _start;
            }),
            onPanUpdate: (d) => setState(() => _current = norm(d.localPosition)),
            onPanEnd: (_) {
              final z = draft;
              setState(() => _start = _current = null);
              // Ignore accidental clicks; a zone needs some size to be useful.
              if (z != null && z.width > 0.03 && z.height > 0.02) {
                widget.onAdd(
                  MotionZone.fromCorners(
                    DateTime.now().microsecondsSinceEpoch.toRadixString(36),
                    z.kind,
                    z.left,
                    z.top,
                    z.right,
                    z.bottom,
                  ),
                );
              }
            },
            child: layer,
          ),
        );
      },
    );
  }
}

class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.color, required this.onTap});
  final Color color;
  final VoidCallback onTap;

  // A fingertip needs a bigger target than a pointer.
  static final size = PlatformInfo.isMobile ? 40.0 : 26.0;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Remove zone',
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
            ),
            child: Icon(Icons.close_rounded, size: size * 0.6, color: Colors.black),
          ),
        ),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  _PreviewPainter(this.boxes);
  final List<(double, double, double, double)> boxes;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.error
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final (l, t, r, b) in boxes) {
      canvas.drawRect(Rect.fromLTRB(l * size.width, t * size.height, r * size.width, b * size.height).inflate(2), p);
    }
  }

  @override
  bool shouldRepaint(covariant _PreviewPainter old) => old.boxes != boxes;
}

class _ZonePainter extends CustomPainter {
  _ZonePainter(this.zones, {required this.draftId, required this.dim});
  final List<MotionZone> zones;
  final String draftId;
  final bool dim;

  @override
  void paint(Canvas canvas, Size size) {
    for (final z in zones) {
      final color = zoneColor(z.kind);
      final r = Rect.fromLTRB(z.left * size.width, z.top * size.height, z.right * size.width, z.bottom * size.height);
      final draft = z.id == draftId;
      final alpha = dim ? 0.55 : 1.0;
      canvas.drawRect(r, Paint()..color = color.withValues(alpha: (draft ? 0.18 : 0.10) * alpha));
      canvas.drawRect(
        r,
        Paint()
          ..color = color.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = draft ? 1.5 : 2,
      );
      if (z.kind == ZoneKind.crossing) _arrows(canvas, r, z.horizontal, color.withValues(alpha: alpha));
      if (!draft && !dim) _label(canvas, r, z.kind.label, color);
    }
  }

  // ↔ (or ↕) shows the direction a crossing is tracked in.
  void _arrows(Canvas canvas, Rect r, bool horizontal, Color color) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final c = r.center;
    final len = math.min(horizontal ? r.width : r.height, 160.0) * 0.35;
    final a = horizontal ? Offset(len, 0) : Offset(0, len);
    final head = math.min(8.0, len / 3);
    canvas.drawLine(c - a, c + a, p);
    for (final (tip, dir) in [(c + a, 1.0), (c - a, -1.0)]) {
      final back = horizontal ? Offset(-head * dir, 0) : Offset(0, -head * dir);
      final side = horizontal ? Offset(0, head * 0.6) : Offset(head * 0.6, 0);
      canvas.drawLine(tip, tip + back + side, p);
      canvas.drawLine(tip, tip + back - side, p);
    }
  }

  void _label(Canvas canvas, Rect r, String text, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Above the zone when there's room, otherwise just inside its top edge.
    final above = r.top - tp.height - 4;
    final bg = Rect.fromLTWH(r.left, above >= 0 ? above : r.top + 2, tp.width + 10, tp.height + 4);
    canvas.drawRRect(RRect.fromRectAndRadius(bg, const Radius.circular(3)), Paint()..color = color);
    tp.paint(canvas, bg.topLeft + const Offset(5, 2));
  }

  @override
  bool shouldRepaint(covariant _ZonePainter old) => true;
}
