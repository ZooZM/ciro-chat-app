import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// The light header of the real UI: Back at the start side, the title and
/// its step label in the middle, Close at the end side (design/screens.md §8).
class FlowHeader extends StatelessWidget {
  const FlowHeader({
    super.key,
    required this.title,
    this.stepLabel,
    this.onClose,
    this.onBack,
  });

  final String title;
  final String? stepLabel;
  final VoidCallback? onClose;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    // Grows with large text instead of overflowing.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 84),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        child: Row(
          children: [
            HeaderButton(
              icon: Icons.arrow_back_ios_new_rounded,
              onTap: onBack,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: FuelColors.textPrimary,
                    ),
                  ),
                  if (stepLabel != null)
                    Text(
                      stepLabel!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: FuelColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            HeaderButton(
              icon: Icons.close_rounded,
              onTap: onClose,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            ),
          ],
        ),
      ),
    );
  }
}

/// A white rounded-square header button; an empty slot of the same size
/// when [onTap] is `null`, so the title stays centered.
class HeaderButton extends StatelessWidget {
  const HeaderButton({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 52,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return SizedBox(width: size, height: size);
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: FuelColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.button),
          side: const BorderSide(color: FuelColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(FuelRadius.button),
          onTap: onTap,
          child: SizedBox(
            width: size,
            height: size,
            child: Icon(icon, size: 22, color: FuelColors.textPrimary),
          ),
        ),
      ),
    );
  }
}
