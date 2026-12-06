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

  /// Arabic joins its letters, so any letter spacing breaks the words
  /// (design/screens.md §5.2). Material's button and label styles carry some.
  static ThemeData _forLocale(Locale locale) {
    if (locale.languageCode != 'ar') return _light;
    TextStyle? flat(TextStyle? s) => s?.copyWith(letterSpacing: 0);
    final t = _light.textTheme;
    return _light.copyWith(
      textTheme: t.copyWith(
        displayLarge: flat(t.displayLarge),
        displayMedium: flat(t.displayMedium),
        displaySmall: flat(t.displaySmall),
        headlineLarge: flat(t.headlineLarge),
        headlineMedium: flat(t.headlineMedium),
        headlineSmall: flat(t.headlineSmall),
        titleLarge: flat(t.titleLarge),
        titleMedium: flat(t.titleMedium),
        titleSmall: flat(t.titleSmall),
        bodyLarge: flat(t.bodyLarge),
        bodyMedium: flat(t.bodyMedium),
        bodySmall: flat(t.bodySmall),
        labelLarge: flat(t.labelLarge),
        labelMedium: flat(t.labelMedium),
        labelSmall: flat(t.labelSmall),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: _forLocale(Localizations.localeOf(context)),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: AppColors.textPrimary),
      child: child,
    ),
  );
}
