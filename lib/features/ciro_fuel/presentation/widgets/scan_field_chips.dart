import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

String scanFieldLabel(ScanField f) => switch (f) {
  ScanField.odometer => 'fuel.capture.field_odometer'.tr(),
  ScanField.dte => 'fuel.capture.field_dte'.tr(),
  ScanField.liters => 'fuel.capture.field_liters'.tr(),
  ScanField.unitPrice => 'fuel.capture.field_unit_price'.tr(),
  ScanField.total => 'fuel.capture.field_total'.tr(),
};

/// One chip per required field: not found, a reading spinner or a locked
/// check (FR-023). Dark pills, as on the real UI's camera screens.
class ScanFieldChips extends StatelessWidget {
  const ScanFieldChips({super.key, required this.fields, required this.states});

  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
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
    final Widget icon = switch (state) {
      ScanFieldState.locked => Container(
        key: const ValueKey('locked'),
        width: 26,
        height: 26,
        decoration: const BoxDecoration(
          color: FuelColors.detect,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.check_rounded, size: 17, color: Colors.white),
      ),
      ScanFieldState.reading => const SizedBox(
        key: ValueKey('reading'),
        width: 22,
        height: 22,
        child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
      ),
      ScanFieldState.notFound => Container(
        key: const ValueKey('notFound'),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white60, width: 2),
        ),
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
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: FuelColors.cameraPill,
          borderRadius: BorderRadius.circular(FuelRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: state == ScanFieldState.notFound
                      ? Colors.white70
                      : Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The hint above the guide box, as a dark pill with the scan icon.
class CameraHintPill extends StatelessWidget {
  const CameraHintPill(this.text, {super.key, this.icon = Icons.crop_free_rounded});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        color: FuelColors.cameraPill,
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: FuelColors.detect, size: 22),
          const SizedBox(width: 10),
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
