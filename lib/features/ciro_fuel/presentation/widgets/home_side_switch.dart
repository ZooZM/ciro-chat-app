import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/home_side.dart';
import 'fuel_style.dart';

/// The Owner / Driver switch of Fuel home (FR-002, design R-17): a white
/// pill with the picked side filled green. Shown only when both sides apply.
class HomeSideSwitch extends StatelessWidget {
  const HomeSideSwitch({
    super.key = const ValueKey('home-side-switch'),
    required this.side,
    required this.onChanged,
  });

  final FuelHomeSide side;
  final ValueChanged<FuelHomeSide> onChanged;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'fuel.home.side_label'.tr(),
      container: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: FuelColors.surface,
          borderRadius: BorderRadius.circular(FuelRadius.pill),
          border: Border.all(color: FuelColors.border),
        ),
        child: Row(
          children: [
            _option(
              FuelHomeSide.owner,
              'fuel.home.side_owner'.tr(),
              Icons.directions_car_filled_outlined,
            ),
            const SizedBox(width: 4),
            _option(
              FuelHomeSide.driver,
              'fuel.home.side_driver'.tr(),
              Icons.person_outline_rounded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(FuelHomeSide value, String label, IconData icon) {
    final picked = value == side;
    final color = picked ? Colors.white : FuelColors.textSecondary;
    return Expanded(
      child: Semantics(
        selected: picked,
        button: true,
        child: Material(
          color: picked ? FuelColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(FuelRadius.pill),
          child: InkWell(
            key: ValueKey('side-${value.name}'),
            borderRadius: BorderRadius.circular(FuelRadius.pill),
            onTap: picked ? null : () => onChanged(value),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 18, color: color),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
