import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/services/guide_box.dart';

/// Dims everything outside the [box]; the corner brackets are white while
/// reading and [AppColors.primary] once locked (FR-020, FR-023).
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

  Color get bracketColor => locked ? AppColors.primary : Colors.white;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = box.toRect(size);
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(14));
    final dim = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(rrect);
    canvas.drawPath(dim, Paint()..color = const Color(0x99000000));

    final p = Paint()
      ..color = bracketColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const len = 28.0;
    for (final sx in [-1.0, 1.0]) {
      for (final sy in [-1.0, 1.0]) {
        final cx = sx < 0 ? rect.left : rect.right;
        final cy = sy < 0 ? rect.top : rect.bottom;
        canvas.drawLine(Offset(cx, cy), Offset(cx - sx * len, cy), p);
        canvas.drawLine(Offset(cx, cy), Offset(cx, cy - sy * len), p);
      }
    }
  }

  @override
  bool shouldRepaint(GuideBoxPainter old) =>
      old.box != box || old.locked != locked;
}
