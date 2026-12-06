import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

class FuelPrices extends Equatable {
  const FuelPrices({required this.priceMilli, required this.updatedAt});

  /// SAR × 1000 per liter.
  final Map<FuelType, int> priceMilli;
  final DateTime updatedAt;

  /// The price in halalas, or `null` when it isn't a whole number of halalas.
  int? halalasFor(FuelType type) {
    final milli = priceMilli[type];
    if (milli == null || milli % 10 != 0) return null;
    return milli ~/ 10;
  }

  @override
  List<Object?> get props => [priceMilli, updatedAt];
}
