import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/rules/liters_display.dart';
import 'fuel_labels.dart';
import 'payment_status_chip.dart';

/// The car, driver and station names of a transaction, with the fallbacks a
/// row shows when a name is not cached.
String transactionCarLabel(TransactionItem item) {
  final car = item.car;
  return car == null
      ? 'fuel.history.unknown_car'.tr()
      : '${car.brand} ${car.model}';
}

String transactionDriverLabel(TransactionItem item) {
  if (item.driverIsOwner) return 'fuel.history.you'.tr();
  return item.driver?.name ?? 'fuel.history.unknown_driver'.tr();
}

String transactionStationLabel(TransactionItem item) =>
    item.station?.name ?? 'fuel.history.unknown_station'.tr();

/// One transaction in a list: car, driver, date and time, liters, amount
/// and the payment status (FR-080).
class TransactionTile extends StatelessWidget {
  const TransactionTile({super.key, required this.item, required this.onTap});

  final TransactionItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = item.transaction;
    final locale = context.locale.toString();
    final when = DateFormat.yMMMd(locale).add_jm().format(t.createdAt.toLocal());
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey('tx-tile-${t.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    transactionCarLabel(item),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  MoneyText(
                    Money(t.amountHalalas),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${transactionDriverLabel(item)} · ${transactionStationLabel(item)}',
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                '$when · ${LitersDisplay.format(t.litersMl)} ${'fuel.common.liters'.tr()} · ${fuelTypeLabel(t.fuelType)}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              PaymentStatusChip(t.status),
            ],
          ),
        ),
      ),
    );
  }
}
