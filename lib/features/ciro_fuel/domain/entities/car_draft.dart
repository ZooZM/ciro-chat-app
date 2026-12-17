import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

/// The add / edit car form (FR-061). Text fields stay as typed; the form
/// cubit validates them with the rules. There is no photo: the server picks
/// the car's image from its brand and model (API.md §5).
///
/// [tagId] is a tag UID the owner just scanned (FR-069), sent as `nfcId`.
/// `null` leaves the car's tag as it is: a car is added without one, and an
/// edit keeps the paired one.
class CarDraft extends Equatable {
  const CarDraft({
    this.brand = '',
    this.model = '',
    this.plateInput = '',
    this.vehicleCategory,
    this.fuelType,
    this.tankCapacityInput = '',
    this.lifetimeKmInput = '',
    this.ownershipCategory = OwnershipCategory.private,
    this.tagId,
  });

  final String brand;
  final String model;
  final String plateInput;
  final VehicleCategory? vehicleCategory;
  final FuelType? fuelType;
  final String tankCapacityInput;
  final String lifetimeKmInput;
  final OwnershipCategory ownershipCategory;
  final String? tagId;

  CarDraft copyWith({
    String? brand,
    String? model,
    String? plateInput,
    VehicleCategory? vehicleCategory,
    FuelType? fuelType,
    String? tankCapacityInput,
    String? lifetimeKmInput,
    OwnershipCategory? ownershipCategory,
    String? tagId,
    bool clearTag = false,
  }) => CarDraft(
    brand: brand ?? this.brand,
    model: model ?? this.model,
    plateInput: plateInput ?? this.plateInput,
    vehicleCategory: vehicleCategory ?? this.vehicleCategory,
    fuelType: fuelType ?? this.fuelType,
    tankCapacityInput: tankCapacityInput ?? this.tankCapacityInput,
    lifetimeKmInput: lifetimeKmInput ?? this.lifetimeKmInput,
    ownershipCategory: ownershipCategory ?? this.ownershipCategory,
    tagId: clearTag ? null : (tagId ?? this.tagId),
  );

  @override
  List<Object?> get props => [
    brand,
    model,
    plateInput,
    vehicleCategory,
    fuelType,
    tankCapacityInput,
    lifetimeKmInput,
    ownershipCategory,
    tagId,
  ];
}
