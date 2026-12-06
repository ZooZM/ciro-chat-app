import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Fuel pages draw on a fixed light background, so their default text must be
/// dark whatever the system theme is.
class FuelPageText extends StatelessWidget {
  const FuelPageText({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DefaultTextStyle.merge(
    style: const TextStyle(color: AppColors.textPrimary),
    child: child,
  );
}
