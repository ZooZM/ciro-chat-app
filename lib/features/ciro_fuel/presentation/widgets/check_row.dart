import 'package:flutter/material.dart';

import 'fuel_style.dart';
import 'icon_box.dart';

/// How a value in a review looks: read and fine, read with a warning
/// (FR-042, FR-046), or plain information.
enum CheckStatus { ok, warning, none }

/// One line of a review card (design/screens.md §8): an icon box, a title, the
/// value under it and a status circle at the other end.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    this.status = CheckStatus.ok,
  });

  final IconData icon;
  final String title;

  /// Text or a [MoneyText]; it takes the row's value color.
  final Widget value;
  final CheckStatus status;

  @override
  Widget build(BuildContext context) {
    final warn = status == CheckStatus.warning;
    final valueColor = switch (status) {
      CheckStatus.ok => FuelColors.primary,
      CheckStatus.warning => FuelColors.warning,
      CheckStatus.none => FuelColors.textSecondary,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          IconBox(
            icon,
            size: 48,
            color: warn ? FuelColors.warning : FuelColors.primary,
            background: warn ? FuelColors.warningLight : FuelColors.primaryLight,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: FuelColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                DefaultTextStyle.merge(
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: valueColor,
                  ),
                  child: value,
                ),
              ],
            ),
          ),
          if (status != CheckStatus.none) ...[
            const SizedBox(width: 12),
            StatusCircle(warning: warn),
          ],
        ],
      ),
    );
  }
}

/// The filled circle at the end of a check row, or of a review header.
class StatusCircle extends StatelessWidget {
  const StatusCircle({super.key, this.warning = false, this.size = 30});

  final bool warning;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: warning ? FuelColors.warning : FuelColors.primary,
        shape: BoxShape.circle,
      ),
      child: Icon(
        warning ? Icons.priority_high_rounded : Icons.check_rounded,
        size: size * 0.6,
        color: Colors.white,
      ),
    );
  }
}

/// A white card holding rows with lines between them.
class RowsCard extends StatelessWidget {
  const RowsCard({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
  });

  final List<Widget> children;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: fuelCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const Divider(),
            children[i],
          ],
        ],
      ),
    );
  }
}
