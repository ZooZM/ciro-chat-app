import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/fuel_enums.dart';

/// The plain label for a payment status (FR-051). Only `completed` says
/// "Paid".
String paymentStatusLabel(PaymentStatus status) =>
    'fuel.payment_status.${status.name}'.tr();

class PaymentStatusChip extends StatelessWidget {
  const PaymentStatusChip(this.status, {super.key});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      PaymentStatus.pending => (AppColors.warning, Icons.schedule),
      PaymentStatus.processing => (AppColors.info, Icons.sync),
      PaymentStatus.completed => (AppColors.success, Icons.check_circle),
      PaymentStatus.failed => (AppColors.error, Icons.error),
      PaymentStatus.canceled => (AppColors.textSecondary, Icons.cancel),
    };
    return Container(
      key: ValueKey('payment-${status.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              paymentStatusLabel(status),
              style: TextStyle(color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
