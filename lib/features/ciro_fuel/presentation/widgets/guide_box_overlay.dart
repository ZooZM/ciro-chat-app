import 'package:flutter/material.dart';

import '../../domain/services/guide_box.dart';
import 'fuel_style.dart';

/// Shades the camera view outside the [box] lightly and draws rounded corner
/// brackets: white while reading, [FuelColors.primary] once locked (FR-020,
/// FR-023).
class GuideBoxOverlay extends StatelessWidget {
  const GuideBoxOverlay({super.key, required this.box, this.locked = false});

  final GuideBox box;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: GuideBoxPainter(box: box, locked: locked),
      ),
    );
  }
}

class GuideBoxPainter extends CustomPainter {
  GuideBoxPainter({required this.box, required this.locked});

  final GuideBox box;
  final bool locked;

  Color get bracketColor => locked ? FuelColors.primary : Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = box.toRect(size);
    const r = 22.0;
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(r));
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(dim, Paint()..color = const Color(0x55000000));

    final p = Paint()
      ..color = bracketColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const len = 44.0;
    // Each corner: a straight run, a quarter circle, a straight run.
    for (final (cx, cy, sx, sy) in [
      (rect.left, rect.top, 1.0, 1.0),
      (rect.right, rect.top, -1.0, 1.0),
      (rect.left, rect.bottom, 1.0, -1.0),
      (rect.right, rect.bottom, -1.0, -1.0),
    ]) {
      final path = Path()
        ..moveTo(cx, cy + sy * len)
        ..lineTo(cx, cy + sy * r)
        ..arcToPoint(
          Offset(cx + sx * r, cy),
          radius: const Radius.circular(r),
          clockwise: sx * sy > 0,
        )
        ..lineTo(cx + sx * len, cy);
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(GuideBoxPainter old) =>
      old.box != box || old.locked != locked;
}
