import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import '../../domain/rules/liters_display.dart';
import 'fuel_error_text.dart';
import 'fuel_labels.dart';

const _valueStyle = TextStyle(
  fontSize: 18,
  fontWeight: FontWeight.w700,
  color: AppColors.textPrimary,
);

/// The read-only result of a locked step (FR-021): the evidence thumbnail, the
/// values as plain text, **Rescan** and **Continue**. There is no text field:
/// the driver cannot type or correct a value.
class LockedValuesPanel extends StatelessWidget {
  const LockedValuesPanel.dashboard({
    super.key,
    required DashboardReading this.dashboardReading,
    required this.evidencePath,
    required this.onRescan,
    required this.onContinue,
    this.sending = false,
    this.error,
    this.slots = const [],
    this.continueLabel,
    this.hideRescan = false,
  }) : pumpReading = null,
       carFuelType = null;

  /// The pump step: liters at the precision read, price and total in SAR with
  /// 2 decimals, and the car's fuel type.
  const LockedValuesPanel.pump({
    super.key,
    required PumpReading this.pumpReading,
    required this.carFuelType,
    required this.evidencePath,
    required this.onRescan,
    required this.onContinue,
    this.sending = false,
    this.error,
    this.slots = const [],
    this.continueLabel,
    this.hideRescan = false,
  }) : dashboardReading = null;

  final DashboardReading? dashboardReading;
  final PumpReading? pumpReading;
  final FuelType? carFuelType;
  final String evidencePath;
  final VoidCallback onRescan;

  /// `null` disables Continue (the gauge is not picked yet, for example).
  final VoidCallback? onContinue;
  final bool sending;
  final FuelErrorCode? error;

  /// Warnings, the gauge picker: shown between the values and the buttons.
  final List<Widget> slots;
  final String? continueLabel;

  /// After the step went through only Finish is left.
  final bool hideRescan;

  List<_Row> _rows() {
    final d = dashboardReading;
    if (d != null) {
      return [
        _Row(
          'fuel.capture.odometer'.tr(),
          Text(
            'fuel.capture.km_value'.tr(
              namedArgs: {
                'value': NumberFormat.decimalPattern().format(d.odometerKm),
              },
            ),
            style: _valueStyle,
          ),
        ),
        if (d.dteKm != null)
          _Row(
            'fuel.capture.range'.tr(),
            Text(
              'fuel.capture.km_value'.tr(namedArgs: {'value': '${d.dteKm}'}),
              style: _valueStyle,
            ),
          ),
      ];
    }
    final r = pumpReading!;
    final priceIsWhole = r.unitPriceMilli % 10 == 0;
    return [
      if (carFuelType != null)
        _Row(
          'fuel.capture.fuel_type'.tr(),
          Text(fuelTypeLabel(carFuelType!), style: _valueStyle),
        ),
      _Row(
        'fuel.capture.liters'.tr(),
        Text(
          '${LitersDisplay.format(r.litersMl, decimals: r.litersDecimals)} '
          "${'fuel.common.liters'.tr()}",
          style: _valueStyle,
        ),
      ),
      _Row(
        'fuel.capture.unit_price'.tr(),
        priceIsWhole
            ? MoneyText(Money(r.unitPriceMilli ~/ 10), style: _valueStyle)
            : Text(
                '${LitersDisplay.format(r.unitPriceMilli, decimals: 3)} '
                "${'fuel.common.sar'.tr()}",
                style: _valueStyle,
              ),
      ),
      _Row(
        'fuel.capture.total'.tr(),
        MoneyText(Money(r.totalHalalas), style: _valueStyle),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Semantics(
                      label: 'fuel.capture.evidence'.tr(),
                      image: true,
                      child: Image.file(
                        File(evidencePath),
                        key: const ValueKey('evidence'),
                        width: 84,
                        height: 84,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 84,
                          height: 84,
                          color: AppColors.surfaceVariant,
                          child: const Icon(Icons.image_outlined),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'fuel.capture.locked_title'.tr(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'fuel.capture.locked_hint'.tr(),
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final r in _rows())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.label,
                          style: const TextStyle(
                            fontSize: 14,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      Flexible(child: r.value),
                    ],
                  ),
                ),
              ...slots,
              if (error != null) ...[
                const SizedBox(height: 8),
                FuelErrorText(error!),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  if (!hideRescan) ...[
                    Expanded(
                      child: OutlinedButton(
                        key: const ValueKey('rescan'),
                        onPressed: sending ? null : onRescan,
                        child: Text('fuel.common.rescan'.tr()),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: hideRescan ? 1 : 2,
                    child: FilledButton(
                      key: const ValueKey('continue'),
                      onPressed: sending ? null : onContinue,
                      child: sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(continueLabel ?? 'fuel.common.continue'.tr()),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Row {
  const _Row(this.label, this.value);
  final String label;
  final Widget value;
}
