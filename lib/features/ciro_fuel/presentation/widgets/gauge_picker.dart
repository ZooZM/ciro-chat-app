import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/rules/liters_display.dart';
import '../../domain/rules/tank_level.dart';

String gaugeLabel(GaugePosition p) => switch (p) {
  GaugePosition.empty => 'fuel.capture.gauge_empty'.tr(),
  GaugePosition.quarter => 'fuel.capture.gauge_quarter'.tr(),
  GaugePosition.half => 'fuel.capture.gauge_half'.tr(),
  GaugePosition.threeQuarters => 'fuel.capture.gauge_three_quarters'.tr(),
  GaugePosition.full => 'fuel.capture.gauge_full'.tr(),
};

/// Empty, ¼, ½, ¾ or full, **none preselected** (FR-045), each with the liters
/// it means for this tank.
class GaugePicker extends StatelessWidget {
  const GaugePicker({
    super.key,
    required this.capacityMl,
    required this.selected,
    required this.onPick,
  });

  final int? capacityMl;
  final GaugePosition? selected;
  final ValueChanged<GaugePosition> onPick;

  @override
  Widget build(BuildContext context) {
    final cap = capacityMl;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'fuel.capture.gauge_title'.tr(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in GaugePosition.values)
              ChoiceChip(
                key: ValueKey('gauge-${p.name}'),
                selected: selected == p,
                onSelected: (_) => onPick(p),
                selectedColor: AppColors.primaryLight,
                label: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(gaugeLabel(p), style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (cap != null)
                      Text(
                        '${LitersDisplay.format(tankLevelMl(p, cap), decimals: 3)} ${'fuel.common.liters'.tr()}',
                        style: const TextStyle(fontSize: 11),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (selected == null) ...[
          const SizedBox(height: 6),
          Text(
            'fuel.capture.gauge_hint'.tr(),
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}
