import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/station.dart';
import 'car_model.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';
import 'fuel_session_model.dart';
import 'fuel_units.dart';

/// `CiroFuelTransactionResponse` (API.md §10) ↔ [FuelTransaction] ↔ the
/// `fuel_transactions` row. The B-16 detail rides on the same DTO and is kept
/// as raw JSON in `detail_json`.
class FuelTransactionModel {
  FuelTransactionModel._();

  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// `null` for a body with no id or with a status or fuel type this app
  /// doesn't know: such a row can't be shown.
  static FuelTransaction? fromJson(Map<String, dynamic> json) {
    final id = readStringOrNull(json['id']);
    final status = FuelEnumCodec.paymentStatus(json['status']);
    final fuel = FuelEnumCodec.fuelType(json['fuelType']);
    if (id == null || status == null || fuel == null) {
      debugPrint(
        '[FuelTransactionModel] unusable transaction: id=$id '
        'status=${json['status']} fuelType=${json['fuelType']}',
      );
      return null;
    }
    // `amountHalalas` is exact; `amountPaid` (SAR) is the fallback.
    final halalas = readNum(json['amountHalalas']);
    final paid = readNum(json['amountPaid']);
    final liters = readNum(json['amountRefueled']);
    // A failed payment with no reason still reads as failed (FR-051).
    final reason =
        FuelEnumCodec.failureReason(json['failureReason']) ??
        (status == PaymentStatus.failed ? PaymentFailureReason.unknown : null);
    return FuelTransaction(
      id: id,
      ownerId: readString(json['ownerId']),
      carId: readString(json['carId']),
      driverId: readString(json['driverId']),
      stationId: readString(json['stationId']),
      verificationId: readString(json['paymentVerificationId']),
      fuelType: fuel,
      amountHalalas:
          halalas?.toInt() ??
          (paid == null ? 0 : FuelUnits.halalasFromSar(paid)),
      litersMl: liters == null ? 0 : FuelUnits.mlFromLiters(liters),
      status: status,
      failureReason: reason,
      createdAt: readDate(json['createdAt']) ?? _epoch,
      updatedAt: readDate(json['updatedAt']) ?? _epoch,
    );
  }

  /// The list fields plus the B-16 detail when the body has it.
  static FuelTransaction? fromDetailJson(Map<String, dynamic> json) {
    final t = fromJson(json);
    if (t == null) return null;
    return t.copyWith(detail: detailFrom(json));
  }

  /// `null` for a body from before B-16 (ids only).
  static FuelTransactionDetail? detailFrom(Map<String, dynamic> json) {
    final car = readMap(json['car']);
    final driver = readMap(json['driver']);
    final station = readMap(json['station']);
    final evidence = readMap(json['evidence']);
    final hasReadings =
        json['readings'] != null ||
        json['skipped'] != null ||
        json['pumpEnteredByOwnerAt'] != null;
    final hasDetail =
        (car != null && car['brand'] != null) ||
        (driver != null && driver['name'] != null) ||
        (station != null && station['name'] != null) ||
        json['unitPrice'] != null ||
        hasReadings ||
        evidence != null;
    if (!hasDetail) return null;
    final price = readNum(json['unitPrice']);
    return FuelTransactionDetail(
      car: car != null && car['brand'] != null ? CarModel.fromJson(car) : null,
      driver: driver == null || readStringOrNull(driver['id']) == null
          ? null
          : Person(
              id: readString(driver['id']),
              name: readStringOrNull(driver['name']),
              avatarUrl: readStringOrNull(driver['avatarUrl']),
            ),
      station: station == null || station['name'] == null
          ? null
          : Station(
              id: readString(station['id']),
              name: readString(station['name']),
              address: readString(station['address']),
              lat: 0,
              lng: 0,
              fuelTypes: const {},
              isActive: true,
            ),
      unitPriceMilli: price == null ? null : FuelUnits.milliFromSar(price),
      readings: FuelSessionModel.readingsFrom(json),
      evidence: {
        if (readBool(evidence?['dashboardBefore'])) CaptureStep.dashboardBefore,
        if (readBool(evidence?['pump'])) CaptureStep.pump,
        if (readBool(evidence?['dashboardAfter'])) CaptureStep.dashboardAfter,
      },
    );
  }

  /// [detailJson] is the raw B-16 response, kept so the detail reads back
  /// offline exactly as the server sent it.
  static Map<String, Object?> toRow(
    FuelTransaction t, {
    Map<String, dynamic>? detailJson,
    DateTime? syncedAt,
  }) => {
    ...FuelSessionModel.transactionToRow(t, syncedAt: syncedAt),
    'detail_json': detailJson == null ? null : jsonEncode(detailJson),
  };

  static FuelTransaction? fromRow(Map<String, Object?> row) {
    final t = FuelSessionModel.transactionFromRow(row);
    final raw = row['detail_json'];
    if (t == null || raw is! String || raw.isEmpty) return t;
    try {
      final map = readMap(jsonDecode(raw));
      return map == null ? t : t.copyWith(detail: detailFrom(map));
    } catch (e) {
      debugPrint('[FuelTransactionModel] detail_json unreadable: $e');
      return t;
    }
  }
}
