import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/station.dart';
import 'car_photo.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'icon_box.dart';

/// The car of an open session (FR-012), in the real UI's green hero card: a
/// caption and the fuel chip on top, the car photo, then the name and plate.
/// The driver side of Fuel home uses it for a single car I drive (FR-075),
/// with its own [caption], the [ownerName] and an [onTap].
class VehicleHeroCard extends StatelessWidget {
  const VehicleHeroCard({
    super.key,
    this.car,
    this.caption,
    this.ownerName,
    this.onTap,
  });

  final Car? car;

  /// Defaults to "Car for this fueling".
  final String? caption;

  /// Shown under the name as "Owner: {name}".
  final String? ownerName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = _card();
    final tap = onTap;
    if (tap == null) return card;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: card,
      ),
    );
  }

  Widget _card() {
    final c = car;
    const white = TextStyle(color: Colors.white);
    return Container(
      key: const ValueKey('vehicle-hero'),
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
      decoration: BoxDecoration(
        gradient: FuelColors.hero,
        borderRadius: BorderRadius.circular(32),
        boxShadow: FuelColors.heroShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                caption ?? 'fuel.start.your_car'.tr(),
                style: white.copyWith(
                  fontSize: 17,
                  color: Colors.white.withValues(alpha: 0.88),
                ),
              ),
              if (c?.fuelType != null)
                Container(
                  key: const ValueKey('fuel-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.local_gas_station_outlined,
                        color: Colors.white,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          fuelTypeLabel(c!.fuelType!),
                          style: white.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
              ),
              child: CarPhoto(
                url: c?.imageUrl,
                size: 168,
                height: 96,
                radius: 18,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                c == null ? 'fuel.start.car_unknown'.tr() : '${c.brand} ${c.model}',
                style: white.copyWith(fontSize: 28, fontWeight: FontWeight.w800),
              ),
              if (c != null)
                Container(
                  key: const ValueKey('plate-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    c.licensePlate,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: FuelColors.textPrimary,
                    ),
                  ),
                ),
            ],
          ),
          if (ownerName != null) ...[
            const SizedBox(height: 6),
            Text(
              'fuel.home.owned_by'.tr(namedArgs: {'name': ownerName!}),
              key: const ValueKey('hero-owner'),
              style: white.copyWith(
                fontSize: 15,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The station of an open session (FR-012).
class StationCard extends StatelessWidget {
  const StationCard({super.key, required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('station-card'),
      padding: const EdgeInsets.all(16),
      decoration: fuelCardDecoration(radius: FuelRadius.tile),
      child: Row(
        children: [
          const IconBox(Icons.location_on_outlined, size: 48),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  station.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  station.address,
                  style: const TextStyle(
                    fontSize: 14,
                    color: FuelColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
