import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

/// The plain label for a payment status (FR-051). Only `completed` says
/// "Paid".
String paymentStatusLabel(PaymentStatus status) =>
    'fuel.payment_status.${status.name}'.tr();

(Color, Color, IconData) _look(PaymentStatus status) => switch (status) {
  PaymentStatus.pending => (
    FuelColors.warning,
    FuelColors.warningLight,
    Icons.schedule_rounded,
  ),
  PaymentStatus.processing => (
    FuelColors.info,
    const Color(0xFFE6F0FA),
    Icons.sync_rounded,
  ),
  PaymentStatus.completed => (
    FuelColors.primary,
    FuelColors.primaryLight,
    Icons.check_rounded,
  ),
  PaymentStatus.failed => (
    FuelColors.error,
    FuelColors.errorLight,
    Icons.error_outline_rounded,
  ),
  PaymentStatus.canceled => (
    FuelColors.textSecondary,
    FuelColors.surfaceVariant,
    Icons.block_rounded,
  ),
};

/// The status pill of the real UI ("Paid automatically" on the receipt).
/// [inline] drops the background, for list rows.
class PaymentStatusChip extends StatelessWidget {
  const PaymentStatusChip(this.status, {super.key, this.inline = false});

  final PaymentStatus status;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final (color, background, icon) = _look(status);
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: inline ? 18 : 20, color: color),
        SizedBox(width: inline ? 4 : 8),
        Flexible(
          child: Text(
            paymentStatusLabel(status),
            style: TextStyle(
              color: color,
              fontSize: inline ? 14 : 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    if (inline) {
      return KeyedSubtree(key: ValueKey('payment-${status.name}'), child: content);
    }
    return Container(
      key: ValueKey('payment-${status.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
      child: content,
    );
  }
}
