import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/rules/liters_display.dart';
import '../../domain/rules/tank_level.dart';
import 'fuel_style.dart';

String gaugeLabel(GaugePosition p) => switch (p) {
  GaugePosition.empty => 'fuel.capture.gauge_empty'.tr(),
  GaugePosition.quarter => 'fuel.capture.gauge_quarter'.tr(),
  GaugePosition.half => 'fuel.capture.gauge_half'.tr(),
  GaugePosition.threeQuarters => 'fuel.capture.gauge_three_quarters'.tr(),
  GaugePosition.full => 'fuel.capture.gauge_full'.tr(),
};

/// Empty, ¼, ½, ¾ or full, **none preselected** (FR-045), each with the liters
/// it means for this tank. On the dashboard-before review sheet (R-6); on
/// dashboard-after only when the step-1 level is missing, and then it asks
/// where the gauge was before fueling ([beforeFueling]).
class GaugePicker extends StatelessWidget {
  const GaugePicker({
    super.key,
    required this.capacityMl,
    required this.selected,
    required this.onPick,
    this.beforeFueling = false,
  });

  final int? capacityMl;
  final GaugePosition? selected;
  final ValueChanged<GaugePosition> onPick;
  final bool beforeFueling;

  @override
  Widget build(BuildContext context) {
    final cap = capacityMl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(
              Icons.local_gas_station_rounded,
              color: FuelColors.primary,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                (beforeFueling
                        ? 'fuel.capture.gauge_title_before'
                        : 'fuel.capture.gauge_title')
                    .tr(),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in GaugePosition.values)
              ChoiceChip(
                key: ValueKey('gauge-${p.name}'),
                selected: selected == p,
                onSelected: (_) => onPick(p),
                showCheckmark: false,
                backgroundColor: FuelColors.surface,
                selectedColor: FuelColors.primaryLight,
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(FuelRadius.iconBox),
                  side: BorderSide(
                    color: selected == p
                        ? FuelColors.primary
                        : FuelColors.border,
                    width: selected == p ? 2 : 1,
                  ),
                ),
                label: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      gaugeLabel(p),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: selected == p
                            ? FuelColors.primaryDark
                            : FuelColors.textPrimary,
                      ),
                    ),
                    if (cap != null)
                      Text(
                        '${LitersDisplay.format(tankLevelMl(p, cap), decimals: 3)} ${'fuel.common.liters'.tr()}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: FuelColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (selected == null) ...[
          const SizedBox(height: 8),
          Text(
            'fuel.capture.gauge_hint'.tr(),
            style: const TextStyle(
              fontSize: 13,
              color: FuelColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}
