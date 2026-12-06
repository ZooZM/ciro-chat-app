import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/fuel_enums.dart';

String scanFieldLabel(ScanField f) => switch (f) {
  ScanField.odometer => 'fuel.capture.field_odometer'.tr(),
  ScanField.dte => 'fuel.capture.field_dte'.tr(),
  ScanField.liters => 'fuel.capture.field_liters'.tr(),
  ScanField.unitPrice => 'fuel.capture.field_unit_price'.tr(),
  ScanField.total => 'fuel.capture.field_total'.tr(),
};

/// One chip per required field: not found, a reading spinner or a locked
/// check (FR-023).
class ScanFieldChips extends StatelessWidget {
  const ScanFieldChips({super.key, required this.fields, required this.states});

  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final f in fields)
          ScanFieldChip(
            key: ValueKey('chip-${f.name}'),
            label: scanFieldLabel(f),
            state: states[f] ?? ScanFieldState.notFound,
          ),
      ],
    );
  }
}

class ScanFieldChip extends StatelessWidget {
  const ScanFieldChip({super.key, required this.label, required this.state});

  final String label;
  final ScanFieldState state;

  @override
  Widget build(BuildContext context) {
    final locked = state == ScanFieldState.locked;
    final Widget icon = switch (state) {
      ScanFieldState.locked => const Icon(
        Icons.check_circle,
        key: ValueKey('locked'),
        size: 16,
        color: AppColors.primary,
      ),
      ScanFieldState.reading => const SizedBox(
        key: ValueKey('reading'),
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      ),
      ScanFieldState.notFound => const Icon(
        Icons.remove,
        key: ValueKey('notFound'),
        size: 16,
        color: Colors.white54,
      ),
    };
    return Semantics(
      label: label,
      value: switch (state) {
        ScanFieldState.locked => 'fuel.capture.field_locked'.tr(),
        ScanFieldState.reading => 'fuel.capture.field_reading'.tr(),
        ScanFieldState.notFound => 'fuel.capture.field_not_found'.tr(),
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: locked ? Colors.white : Colors.black54,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: locked ? AppColors.textPrimary : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
