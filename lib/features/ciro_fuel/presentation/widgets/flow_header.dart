import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Title, optional step label, Back and Close (design/screens.md §3).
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
      constraints: const BoxConstraints(minHeight: 76),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Row(
          children: [
            _RoundButton(
              icon: Icons.close,
              onTap: onClose,
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            ),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  if (stepLabel != null)
                    Text(
                      stepLabel!,
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary),
                    ),
                ],
              ),
            ),
            _RoundButton(
              icon: Icons.arrow_back_ios_new,
              onTap: onBack,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, this.onTap, this.tooltip});

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return const SizedBox(width: 48, height: 48);
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 20, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }
}
