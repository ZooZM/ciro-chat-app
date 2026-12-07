import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/station.dart';
import '../../domain/rules/liters_display.dart';
import 'check_row.dart';
import 'fuel_error_text.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';

/// The read-only result of a locked step (FR-021): the values as check rows
/// (design/screens.md §8, R-3, R-7), **Rescan** and **Continue**. There is no
/// text field: the driver cannot type or correct a value.
///
/// The dashboard steps show it as a sheet over the photo; the pump step shows
/// it as a light page with the photo on top.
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
    this.warnings = const {},
    this.capturedAt,
    this.car,
    this.station,
  }) : pumpReading = null,
       carFuelType = null,
       priceChecked = false;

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
    this.warnings = const {},
    this.capturedAt,
    this.priceChecked = false,
  }) : dashboardReading = null,
       car = null,
       station = null;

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

  /// Turns the matching rows amber (FR-042).
  final Set<PumpWarning> warnings;
  final DateTime? capturedAt;

  /// The session's car and station, as rows of the dashboard review.
  final Car? car;
  final Station? station;

  /// The published price was known, so the price-match row can say whether
  /// the pump agrees with it (R-8).
  final bool priceChecked;

  bool get _isPump => pumpReading != null;

  CheckStatus _status(PumpWarning w) =>
      warnings.contains(w) ? CheckStatus.warning : CheckStatus.ok;

  List<Widget> _rows() {
    final d = dashboardReading;
    if (d != null) {
      final c = car;
      final s = station;
      return [
        if (c != null)
          CheckRow(
            icon: Icons.directions_car_filled_outlined,
            title: 'fuel.capture.row_car'.tr(),
            value: Text('${c.brand} ${c.model} · ${c.licensePlate}'),
          ),
        CheckRow(
          icon: Icons.speed_rounded,
          title: 'fuel.capture.odometer'.tr(),
          status: _status(PumpWarning.odometerDrop),
          value: Text(
            'fuel.capture.km_value'.tr(
              namedArgs: {
                'value': NumberFormat.decimalPattern().format(d.odometerKm),
              },
            ),
          ),
        ),
        if (d.dteKm != null)
          CheckRow(
            icon: Icons.add_road_rounded,
            title: 'fuel.capture.range'.tr(),
            value: Text(
              'fuel.capture.km_value'.tr(namedArgs: {'value': '${d.dteKm}'}),
            ),
          ),
        if (s != null)
          CheckRow(
            icon: Icons.location_on_outlined,
            title: 'fuel.capture.row_station'.tr(),
            status: CheckStatus.none,
            value: Text(s.name),
          ),
      ];
    }
    final r = pumpReading!;
    final priceIsWhole = r.unitPriceMilli % 10 == 0;
    final mismatch = warnings.contains(PumpWarning.priceMismatch);
    return [
      CheckRow(
        icon: Icons.account_balance_wallet_outlined,
        title: 'fuel.capture.total'.tr(),
        status: _status(PumpWarning.totalMismatch),
        value: MoneyText(Money(r.totalHalalas)),
      ),
      CheckRow(
        icon: Icons.water_drop_outlined,
        title: 'fuel.capture.liters'.tr(),
        status: _status(PumpWarning.litersOverTank),
        value: Text(
          '${LitersDisplay.format(r.litersMl, decimals: r.litersDecimals)} '
          "${'fuel.common.liters'.tr()}",
        ),
      ),
      CheckRow(
        icon: Icons.local_gas_station_outlined,
        title: 'fuel.capture.unit_price'.tr(),
        status: _status(PumpWarning.priceMismatch),
        value: priceIsWhole
            ? MoneyText(Money(r.unitPriceMilli ~/ 10))
            : Text(
                '${LitersDisplay.format(r.unitPriceMilli, decimals: 3)} '
                "${'fuel.common.sar'.tr()}",
              ),
      ),
      if (carFuelType != null)
        CheckRow(
          icon: Icons.opacity_rounded,
          title: 'fuel.capture.fuel_type'.tr(),
          status: _status(PumpWarning.stationFuelUnsupported),
          value: Text(fuelTypeLabel(carFuelType!)),
        ),
      if (priceChecked)
        CheckRow(
          key: const ValueKey('price-match'),
          icon: Icons.verified_user_outlined,
          title: 'fuel.capture.price_match'.tr(),
          status: mismatch ? CheckStatus.warning : CheckStatus.ok,
          value: Text(
            mismatch
                ? 'fuel.capture.price_match_no'.tr()
                : 'fuel.capture.price_match_ok'.tr(),
          ),
        ),
    ];
  }

  String _subtitle(BuildContext context) {
    final at = capturedAt;
    if (at == null || _isPump) return 'fuel.capture.locked_hint'.tr();
    return 'fuel.capture.live_photo'.tr(
      namedArgs: {
        'time': DateFormat.jm(context.locale.toString()).format(at.toLocal()),
      },
    );
  }

  Widget _heading(BuildContext context) {
    final title = Text(
      'fuel.capture.locked_title'.tr(),
      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
    );
    final subtitle = Text(
      _subtitle(context),
      style: const TextStyle(fontSize: 14, color: FuelColors.textSecondary),
    );
    if (_isPump) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, subtitle],
      );
    }
    return Row(
      children: [
        StatusCircle(warning: warnings.isNotEmpty, size: 52),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, subtitle],
          ),
        ),
      ],
    );
  }

  Widget _buttons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const ValueKey('continue'),
          onPressed: sending ? null : onContinue,
          icon: sending
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded),
          label: Text(continueLabel ?? 'fuel.common.continue'.tr()),
        ),
        if (!hideRescan) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('rescan'),
            onPressed: sending ? null : onRescan,
            icon: const Icon(Icons.refresh_rounded),
            label: Text('fuel.common.rescan'.tr()),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isPump) ...[
          _PhotoCard(path: evidencePath),
          const SizedBox(height: 18),
        ] else ...[
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: FuelColors.border,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        _heading(context),
        const SizedBox(height: 14),
        RowsCard(children: _rows()),
        ...slots,
        if (error != null) ...[
          const SizedBox(height: 10),
          FuelErrorText(error!),
        ],
        const SizedBox(height: 18),
        _buttons(),
      ],
    );
    if (_isPump) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: content,
        ),
      );
    }
    return Container(
      decoration: const BoxDecoration(
        color: FuelColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
          child: content,
        ),
      ),
    );
  }
}

/// The pump photo with the "photo read" badge (real UI's pump review).
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(FuelRadius.tile),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'fuel.capture.evidence'.tr(),
              image: true,
              child: Image.file(
                File(path),
                key: const ValueKey('evidence'),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: FuelColors.camera,
                  child: Center(
                    child: Icon(
                      Icons.image_outlined,
                      color: Colors.white54,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 12,
              end: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: FuelColors.surface,
                  borderRadius: BorderRadius.circular(FuelRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: FuelColors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'fuel.capture.photo_read'.tr(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FuelColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
