import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// The rounded light-green square that holds an icon in the real UI's rows.
class IconBox extends StatelessWidget {
  const IconBox(
    this.icon, {
    super.key,
    this.size = 52,
    this.color = FuelColors.primary,
    this.background = FuelColors.primaryLight,
    this.radius = FuelRadius.iconBox,
  });

  final IconData icon;
  final double size;
  final Color color;
  final Color background;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: size * 0.46, color: color),
    );
  }
}
