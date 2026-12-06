import 'package:equatable/equatable.dart';

import 'car.dart';
import 'fuel_enums.dart';
import 'person.dart';
import 'readings.dart';
import 'station.dart';

/// The charge the server made (or is making) for an accepted session
/// (data-model §3.5). [detail] is filled once B-16's `GET /:id` was read.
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
    this.detail,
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
  final FuelTransactionDetail? detail;

  FuelTransaction copyWith({
    PaymentStatus? status,
    PaymentFailureReason? failureReason,
    FuelTransactionDetail? detail,
  }) => FuelTransaction(
    id: id,
    ownerId: ownerId,
    carId: carId,
    driverId: driverId,
    stationId: stationId,
    verificationId: verificationId,
    fuelType: fuelType,
    amountHalalas: amountHalalas,
    litersMl: litersMl,
    status: status ?? this.status,
    failureReason: failureReason ?? this.failureReason,
    createdAt: createdAt,
    updatedAt: updatedAt,
    detail: detail ?? this.detail,
  );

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
    detail,
  ];
}

/// What B-16 adds to one transaction: the car, driver and station, the
/// price, the readings and which of the three photos exist (data-model §3.5).
/// `ocrRaw` is never part of it.
class FuelTransactionDetail extends Equatable {
  const FuelTransactionDetail({
    this.car,
    this.driver,
    this.station,
    this.unitPriceMilli,
    this.readings = SessionReadings.empty,
    this.evidence = const {},
  });

  final Car? car;
  final Person? driver;
  final Station? station;
  final int? unitPriceMilli;
  final SessionReadings readings;

  /// The steps whose photo the server holds.
  final Set<CaptureStep> evidence;

  bool get evidenceVisible => evidence.isNotEmpty;

  @override
  List<Object?> get props => [
    car,
    driver,
    station,
    unitPriceMilli,
    readings,
    evidence,
  ];
}

/// The history filters (FR-080). [month] is the first day of a calendar
/// month in Asia/Riyadh, as `DateTime.utc(year, month)`.
class TransactionFilter extends Equatable {
  const TransactionFilter({
    this.carId,
    this.driverId,
    this.month,
    this.statuses = const {},
  });

  static const TransactionFilter none = TransactionFilter();

  final String? carId;
  final String? driverId;
  final DateTime? month;
  final Set<PaymentStatus> statuses;

  bool get isEmpty =>
      carId == null && driverId == null && month == null && statuses.isEmpty;

  TransactionFilter copyWith({
    String? carId,
    bool clearCar = false,
    String? driverId,
    bool clearDriver = false,
    DateTime? month,
    bool clearMonth = false,
    Set<PaymentStatus>? statuses,
  }) => TransactionFilter(
    carId: clearCar ? null : (carId ?? this.carId),
    driverId: clearDriver ? null : (driverId ?? this.driverId),
    month: clearMonth ? null : (month ?? this.month),
    statuses: statuses ?? this.statuses,
  );

  @override
  List<Object?> get props => [carId, driverId, month, statuses];
}

/// This month's spending: completed payments only (FR-083).
class MonthlyTotals extends Equatable {
  const MonthlyTotals({this.spentHalalas = 0, this.litersMl = 0});

  final int spentHalalas;
  final int litersMl;

  @override
  List<Object?> get props => [spentHalalas, litersMl];
}
