import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/station.dart';
import 'car_photo.dart';
import 'fuel_labels.dart';

/// The car and the station of a just-started session (FR-012). With no car in
/// the cache the header shows a generic title.
class SessionSummaryCard extends StatelessWidget {
  const SessionSummaryCard({super.key, this.car, this.station});

  final Car? car;
  final Station? station;

  @override
  Widget build(BuildContext context) {
    final c = car;
    final s = station;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CarPhoto(url: c?.imageUrl, size: 64),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c == null
                          ? 'fuel.start.car_unknown'.tr()
                          : '${c.brand} ${c.model}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (c != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        c.licensePlate,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      if (c.fuelType != null)
                        Text(
                          fuelTypeLabel(c.fuelType!),
                          style: const TextStyle(
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (s != null) ...[
            const Divider(height: 24),
            Row(
              children: [
                const Icon(
                  Icons.local_gas_station_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        s.address,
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
          ],
        ],
      ),
    );
  }
}
