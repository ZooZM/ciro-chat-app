import 'package:flutter/material.dart';

/// Ciro Fuel's palette, from the real UI (specs/027-ciro-fuel/design/screens.md
/// §8.1). Member names match `AppColors` so Fuel widgets read the same way;
/// only Fuel screens use it.
abstract final class FuelColors {
  static const Color primary = Color(0xFF0E6B52);
  static const Color primaryDark = Color(0xFF0E5A47);
  static const Color primaryLight = Color(0xFFE2F3EC);

  /// A camera field that has locked.
  static const Color detect = Color(0xFF2EB875);

  static const Color background = Color(0xFFF3F6F9);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEEF2F5);

  static const Color textPrimary = Color(0xFF18212B);
  static const Color textSecondary = Color(0xFF7B8794);

  /// Lines inside cards.
  static const Color divider = Color(0xFFE9EEF2);

  /// Card, tile and button borders.
  static const Color border = Color(0xFFE1E7EC);

  static const Color error = Color(0xFFD64545);
  static const Color errorLight = Color(0xFFFDECEC);
  static const Color success = primary;
  static const Color warning = Color(0xFFB26A00);
  static const Color warningLight = Color(0xFFFFF4E0);
  static const Color info = Color(0xFF2B6CB0);

  /// The dark camera screens.
  static const Color camera = Color(0xFF0A1411);
  static const Color cameraPill = Color(0x990A1411);
  static const Color cameraButton = Color(0x24FFFFFF);

  /// The car card on the start screen.
  static const LinearGradient hero = LinearGradient(
    begin: AlignmentDirectional.topEnd,
    end: AlignmentDirectional.bottomStart,
    colors: [Color(0xFF0C4A3C), Color(0xFF16654F), Color(0xFF3A9F86)],
    stops: [0, 0.55, 1],
  );

  /// The wallet card on the owner home and the receipt.
  static const LinearGradient wallet = LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [
      Color(0xFF4FB66A),
      Color(0xFF137068),
      Color(0xFF0D5466),
      Color(0xFF0B4A5A),
      Color(0xFF47B36A),
    ],
    stops: [0, 0.28, 0.55, 0.85, 1],
  );

  static const List<BoxShadow> cardShadow = [
    BoxShadow(color: Color(0x0F18212B), blurRadius: 18, offset: Offset(0, 6)),
  ];

  static const List<BoxShadow> heroShadow = [
    BoxShadow(color: Color(0x330E6B52), blurRadius: 28, offset: Offset(0, 12)),
  ];
}

/// Corner radii of the real UI.
abstract final class FuelRadius {
  static const double card = 24;
  static const double tile = 20;
  static const double button = 18;
  static const double iconBox = 16;
  static const double pill = 999;
}

/// The Cairo font, bundled in `assets/fonts/cairo/` (never fetched).
abstract final class FuelFont {
  static const String family = 'Cairo';
}

/// A white rounded card with a light border, the base of most Fuel cards.
BoxDecoration fuelCardDecoration({
  double radius = FuelRadius.card,
  bool shadow = false,
  Color color = FuelColors.surface,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: FuelColors.border),
  boxShadow: shadow ? FuelColors.cardShadow : null,
);
