import 'dart:ui' show Rect, Size;

import 'package:equatable/equatable.dart';

/// The rectangle the driver aims the phone at, as fractions (0–1) of the
/// camera preview (R7). Only text inside it is read (FR-020).
class GuideBox extends Equatable {
  const GuideBox({
    required this.widthFraction,
    required this.heightFraction,
    this.centerX = 0.5,
    this.centerY = 0.5,
  });

  /// Wide and short: a dashboard odometer and D.T.E. line.
  static const GuideBox dashboard = GuideBox(
    widthFraction: 0.86,
    heightFraction: 0.34,
  );

  /// Taller, because pump displays stack three rows.
  static const GuideBox pump = GuideBox(
    widthFraction: 0.80,
    heightFraction: 0.46,
  );

  final double widthFraction;
  final double heightFraction;
  final double centerX;
  final double centerY;

  /// The box in preview logical pixels.
  Rect toRect(Size preview) {
    final w = preview.width * widthFraction;
    final h = preview.height * heightFraction;
    final cx = preview.width * centerX;
    final cy = preview.height * centerY;
    return Rect.fromLTWH(cx - w / 2, cy - h / 2, w, h);
  }

  @override
  List<Object?> get props => [widthFraction, heightFraction, centerX, centerY];
}
