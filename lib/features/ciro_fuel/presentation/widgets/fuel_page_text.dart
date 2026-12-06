import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Fuel pages draw on a fixed light background, so their text, buttons and
/// cards must be light-themed whatever the app theme is (the app runs
/// `ThemeData.dark`, which would give Material widgets light text on white).
class FuelPageText extends StatelessWidget {
  const FuelPageText({super.key, required this.child});

  final Widget child;

  static final ThemeData _light = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.primary,
      brightness: Brightness.light,
    ),
    scaffoldBackgroundColor: AppColors.background,
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: _light,
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: AppColors.textPrimary),
      child: child,
    ),
  );
}
