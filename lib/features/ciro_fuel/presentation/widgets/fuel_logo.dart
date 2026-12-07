import 'package:flutter/material.dart';

import '../../../../core/theme/app_logo.dart';
import 'fuel_style.dart';

/// The "ciro FUEL" lockup of the real UI: the app's bubble logo, the word
/// "ciro" and "FUEL" spaced out under it. The words are Latin, so the lockup
/// always reads left to right.
class FuelLogo extends StatelessWidget {
  const FuelLogo({super.key, this.height = 40, this.onDark = false});

  final double height;

  /// White "ciro" on the wallet card.
  final bool onDark;

  static const Color _fuelGreen = Color(0xFF3FAE49);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: 'Ciro Fuel',
        excludeSemantics: true,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              AppLogo.assetPath,
              height: height,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => SizedBox(height: height),
            ),
            SizedBox(width: height * 0.18),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ciro',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: FuelFont.family,
                    fontSize: height * 0.82,
                    height: 0.95,
                    fontWeight: FontWeight.w800,
                    color: onDark ? Colors.white : FuelColors.textPrimary,
                  ),
                ),
                Text(
                  'FUEL',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: FuelFont.family,
                    fontSize: height * 0.24,
                    height: 1,
                    fontWeight: FontWeight.w700,
                    letterSpacing: height * 0.24,
                    color: _fuelGreen,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
