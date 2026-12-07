import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import 'car_photo.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';

/// The "No tag" badge for a car Ciro has not paired a tag with yet.
class NoTagBadge extends StatelessWidget {
  const NoTagBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: FuelColors.warningLight,
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
      child: Text(
        'fuel.cars.no_tag'.tr(),
        style: const TextStyle(
          fontSize: 12,
          color: FuelColors.warning,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

String _carName(Car car) => '${car.brand} ${car.model}';

/// A car in a list: photo, brand and model, plate, and a "No tag" badge when
/// Ciro has not paired a tag yet.
class CarTile extends StatelessWidget {
  const CarTile({super.key, required this.car, required this.onTap});

  final Car car;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FuelColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        side: const BorderSide(color: FuelColors.border),
      ),
      child: InkWell(
        key: ValueKey('car-tile-${car.id}'),
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CarPhoto(url: car.imageUrl, size: 84, height: 60, radius: 14),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _carName(car),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      car.fuelType != null && car.relation == CarRelation.driver
                          ? '${car.licensePlate} · ${fuelTypeLabel(car.fuelType!)}'
                          : car.licensePlate,
                      style: const TextStyle(color: FuelColors.textSecondary),
                    ),
                    if (car.relation == CarRelation.driver &&
                        car.owner?.name != null)
                      Text(
                        'fuel.home.owned_by'.tr(
                          namedArgs: {'name': car.owner!.name!},
                        ),
                        key: ValueKey('car-owner-${car.id}'),
                        style: const TextStyle(
                          color: FuelColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    if (!car.hasTag) ...[
                      const SizedBox(height: 6),
                      NoTagBadge(key: ValueKey('no-tag-${car.id}')),
                    ],
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: FuelColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A car in the owner home's horizontal row (real UI): the photo on top,
/// the name and the plate under it. Same keys as [CarTile].
class CarCard extends StatelessWidget {
  const CarCard({
    super.key,
    required this.car,
    required this.onTap,
    this.width = 168,
  });

  final Car car;
  final VoidCallback onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Material(
        color: FuelColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.tile),
          side: const BorderSide(color: FuelColors.border),
        ),
        child: InkWell(
          key: ValueKey('car-tile-${car.id}'),
          borderRadius: BorderRadius.circular(FuelRadius.tile),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CarPhoto(
                  url: car.imageUrl,
                  size: width - 20,
                  height: 92,
                  radius: 14,
                  fit: BoxFit.contain,
                ),
                const SizedBox(height: 10),
                Text(
                  _carName(car),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    car.licensePlate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      color: FuelColors.textSecondary,
                    ),
                  ),
                ),
                if (car.relation == CarRelation.driver &&
                    car.owner?.name != null)
                  Text(
                    'fuel.home.owned_by'.tr(
                      namedArgs: {'name': car.owner!.name!},
                    ),
                    key: ValueKey('car-owner-${car.id}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: FuelColors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                if (!car.hasTag) ...[
                  const SizedBox(height: 6),
                  NoTagBadge(key: ValueKey('no-tag-${car.id}')),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
