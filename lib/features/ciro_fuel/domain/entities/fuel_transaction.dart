import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

/// The charge the server made (or is making) for an accepted session
/// (data-model §3.5). Detail (B-16) is added with the history screens.
class FuelTransaction extends Equatable {
  const FuelTransaction({
    required this.id,
    required this.ownerId,
    required this.carId,
    required this.driverId,
    required this.stationId,
    required this.verificationId,
    required this.fuelType,
    required this.amountHalalas,
    required this.litersMl,
    required this.status,
    this.failureReason,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String carId;
  final String driverId;
  final String stationId;
  final String verificationId;
  final FuelType fuelType;
  final int amountHalalas;
  final int litersMl;
  final PaymentStatus status;
  final PaymentFailureReason? failureReason;
  final DateTime createdAt;
  final DateTime updatedAt;

  @override
  List<Object?> get props => [
    id,
    ownerId,
    carId,
    driverId,
    stationId,
    verificationId,
    fuelType,
    amountHalalas,
    litersMl,
    status,
    failureReason,
    createdAt,
    updatedAt,
  ];
}
