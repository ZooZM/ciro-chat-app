import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import 'fuel_labels.dart';
import 'car_photo.dart';

/// A car in a list: photo, brand and model, plate, and a "No tag" badge when
/// Ciro has not paired a tag yet.
class CarTile extends StatelessWidget {
  const CarTile({super.key, required this.car, required this.onTap});

  final Car car;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: ValueKey('car-tile-${car.id}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CarPhoto(url: car.imageUrl, size: 56),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${car.brand} ${car.model}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      car.fuelType != null && car.relation == CarRelation.driver
                          ? '${car.licensePlate} · ${fuelTypeLabel(car.fuelType!)}'
                          : car.licensePlate,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    if (car.relation == CarRelation.driver &&
                        car.owner?.name != null)
                      Text(
                        'fuel.home.owned_by'.tr(
                          namedArgs: {'name': car.owner!.name!},
                        ),
                        key: ValueKey('car-owner-${car.id}'),
                        style: const TextStyle(
                          color: AppColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                    if (!car.hasTag) ...[
                      const SizedBox(height: 6),
                      Container(
                        key: ValueKey('no-tag-${car.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFF4E0),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          'fuel.cars.no_tag'.tr(),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Color(0xFFB26A00),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
