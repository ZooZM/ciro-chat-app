import 'package:flutter/foundation.dart';

import '../../domain/entities/fuel_enums.dart';

/// Wire value ↔ enum. An unknown wire value gives `null` and a log line,
/// never an exception (data-model §6).
class FuelEnumCodec {
  FuelEnumCodec._();

  static const _fuelType = {
    FuelType.gasoline91: 'gasoline_91',
    FuelType.gasoline95: 'gasoline_95',
    FuelType.gasoline98: 'gasoline_98',
    FuelType.diesel: 'diesel',
    FuelType.kerosene: 'kerosene',
  };
  static const _vehicleCategory = {
    VehicleCategory.sedan: 'sedan',
    VehicleCategory.suv: 'suv',
    VehicleCategory.crossover: 'crossover',
    VehicleCategory.pickupTruck: 'pickup_truck',
    VehicleCategory.hatchback: 'hatchback',
    VehicleCategory.coupe: 'coupe',
    VehicleCategory.minivan: 'minivan',
    VehicleCategory.commercialVan: 'commercial_van',
    VehicleCategory.truck: 'truck',
  };
  static const _ownership = {
    OwnershipCategory.private: 'private',
    OwnershipCategory.family: 'family',
    OwnershipCategory.business: 'business',
  };
  static const _sessionStatus = {
    SessionStatus.tagScanned: 'nfc-scanned',
    SessionStatus.dashboardBeforeDone: 'dashboard-before-fueling',
    SessionStatus.pumpDone: 'pump-reading-captured',
    SessionStatus.dashboardAfterDone: 'dashboard-after-fueling',
    SessionStatus.accepted: 'accepted',
    SessionStatus.rejected: 'rejected',
    SessionStatus.expired: 'expired',
    SessionStatus.canceled: 'canceled',
  };
  static const _rejection = {
    RejectionReason.carFuelTypeMismatch: 'car-fuel-type-mismatch',
    RejectionReason.stationFuelTypeUnsupported: 'station-fuel-type-unsupported',
    RejectionReason.litersExceedTank: 'fuel-volume-exceeds-tank-capacity',
    RejectionReason.unitPriceMismatch: 'unit-price-mismatch',
    RejectionReason.totalMismatch: 'total-amount-mismatch',
  };
  static const _payment = {
    PaymentStatus.pending: 'pending',
    PaymentStatus.processing: 'processing',
    PaymentStatus.completed: 'completed',
    PaymentStatus.failed: 'failed',
    PaymentStatus.canceled: 'canceled',
  };
  static const _failureReason = {
    PaymentFailureReason.insufficientBalance: 'insufficient_balance',
    PaymentFailureReason.transferError: 'transfer_error',
  };
  static const _invitation = {
    InvitationStatus.sent: 'sent',
    InvitationStatus.accepted: 'accepted',
    InvitationStatus.rejected: 'rejected',
  };
  static const _topUp = {
    TopUpStatus.initiating: 'initiating',
    TopUpStatus.pending: 'pending',
    TopUpStatus.completed: 'completed',
    TopUpStatus.failed: 'failed',
  };

  static T? _decode<T>(Map<T, String> map, Object? wire, String what) {
    if (wire == null) return null;
    for (final e in map.entries) {
      if (e.value == wire) return e.key;
    }
    debugPrint('[FuelEnumCodec] unknown $what: $wire');
    return null;
  }

  static FuelType? fuelType(Object? w) => _decode(_fuelType, w, 'fuelType');
  static String fuelTypeToWire(FuelType t) => _fuelType[t]!;

  static VehicleCategory? vehicleCategory(Object? w) =>
      _decode(_vehicleCategory, w, 'vehicleCategory');
  static String vehicleCategoryToWire(VehicleCategory t) => _vehicleCategory[t]!;

  static OwnershipCategory? ownership(Object? w) =>
      _decode(_ownership, w, 'ownershipCategory');
  static String ownershipToWire(OwnershipCategory t) => _ownership[t]!;

  static SessionStatus? sessionStatus(Object? w) =>
      _decode(_sessionStatus, w, 'sessionStatus');
  static String sessionStatusToWire(SessionStatus t) => _sessionStatus[t]!;

  static RejectionReason? rejection(Object? w) =>
      _decode(_rejection, w, 'rejectionReason');
  static String rejectionToWire(RejectionReason t) => _rejection[t]!;

  static PaymentStatus? paymentStatus(Object? w) =>
      _decode(_payment, w, 'paymentStatus');
  static String paymentStatusToWire(PaymentStatus t) => _payment[t]!;

  /// A missing or unknown reason on a failed payment reads as `unknown`.
  static PaymentFailureReason? failureReason(Object? w) {
    if (w == null) return null;
    return _decode(_failureReason, w, 'failureReason') ??
        PaymentFailureReason.unknown;
  }

  static InvitationStatus? invitation(Object? w) =>
      _decode(_invitation, w, 'invitationStatus');
  static String invitationToWire(InvitationStatus t) => _invitation[t]!;

  static TopUpStatus? topUp(Object? w) => _decode(_topUp, w, 'topUpStatus');
}
