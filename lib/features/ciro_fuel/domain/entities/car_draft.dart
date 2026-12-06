import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

/// The add / edit car form (FR-061). Text fields stay as typed; the form
/// cubit validates them with the rules.
class CarDraft extends Equatable {
  const CarDraft({
    this.brand = '',
    this.model = '',
    this.plateInput = '',
    this.vehicleCategory,
    this.fuelType,
    this.tankCapacityInput = '',
    this.lifetimeKmInput = '',
    this.localPhotoPath,
    this.uploadedPhotoUrl,
    this.ownershipCategory = OwnershipCategory.private,
  });

  final String brand;
  final String model;
  final String plateInput;
  final VehicleCategory? vehicleCategory;
  final FuelType? fuelType;
  final String tankCapacityInput;
  final String lifetimeKmInput;

  /// Picked on the phone, not uploaded yet.
  final String? localPhotoPath;

  /// After `POST /chat/upload`, or the car's current photo when editing.
  final String? uploadedPhotoUrl;
  final OwnershipCategory ownershipCategory;

  bool get hasPhoto => localPhotoPath != null || uploadedPhotoUrl != null;

  CarDraft copyWith({
    String? brand,
    String? model,
    String? plateInput,
    VehicleCategory? vehicleCategory,
    FuelType? fuelType,
    String? tankCapacityInput,
    String? lifetimeKmInput,
    String? localPhotoPath,
    String? uploadedPhotoUrl,
    bool clearLocalPhoto = false,
    bool clearUploadedPhoto = false,
    OwnershipCategory? ownershipCategory,
  }) => CarDraft(
    brand: brand ?? this.brand,
    model: model ?? this.model,
    plateInput: plateInput ?? this.plateInput,
    vehicleCategory: vehicleCategory ?? this.vehicleCategory,
    fuelType: fuelType ?? this.fuelType,
    tankCapacityInput: tankCapacityInput ?? this.tankCapacityInput,
    lifetimeKmInput: lifetimeKmInput ?? this.lifetimeKmInput,
    localPhotoPath: clearLocalPhoto
        ? null
        : (localPhotoPath ?? this.localPhotoPath),
    uploadedPhotoUrl: clearUploadedPhoto
        ? null
        : (uploadedPhotoUrl ?? this.uploadedPhotoUrl),
    ownershipCategory: ownershipCategory ?? this.ownershipCategory,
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
    localPhotoPath,
    uploadedPhotoUrl,
    ownershipCategory,
  ];
}
