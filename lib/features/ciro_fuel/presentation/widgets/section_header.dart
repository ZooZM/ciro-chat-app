import 'package:flutter/material.dart';

import 'fuel_style.dart';

/// A section title with an optional link at the other end ("See all",
/// "Add car"). A Wrap, so at a large text size the link drops below.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.actionKey,
    this.actionIcon,
    this.onAction,
  });

  final String title;
  final String? actionLabel;
  final Key? actionKey;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final label = actionLabel;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: FuelColors.textPrimary,
          ),
        ),
        if (label != null && onAction != null)
          actionIcon == null
              ? TextButton(key: actionKey, onPressed: onAction, child: Text(label))
              : TextButton.icon(
                  key: actionKey,
                  onPressed: onAction,
                  icon: Icon(actionIcon, size: 20),
                  label: Text(label),
                ),
      ],
    );
  }
}
