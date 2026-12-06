import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

class Station extends Equatable {
  const Station({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.fuelTypes,
    required this.isActive,
  });

  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final Set<FuelType> fuelTypes;
  final bool isActive;

  @override
  List<Object?> get props => [id, name, address, lat, lng, fuelTypes, isActive];
}
