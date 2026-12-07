import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/models/fuel_session_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Map<String, dynamic> load(String name) =>
      jsonDecode(
            File(
              'test/features/ciro_fuel/data/models/fixtures/session/$name.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;

  FuelSession parse(String name) => FuelSessionModel.fromJson(load(name))!;

  group('start', () {
    test('nfc-scanned without B-15 defaults to no hint', () {
      final s = parse('start_plain');
      expect(s.status, SessionStatus.tagScanned);
      expect(s.ownerWalletCoversFullTank, isTrue);
      expect(s.nextStep, CaptureStep.dashboardBefore);
      expect(s.id, 'v1');
      expect(s.carId, 'c1');
    });

    test('ownerWalletCoversFullTank true and false', () {
      expect(parse('start_covers').ownerWalletCoversFullTank, isTrue);
      expect(parse('start_low_balance').ownerWalletCoversFullTank, isFalse);
    });
  });

  group('each step status', () {
    test('before → pump is next; image field → evidenceUploaded', () {
      final s = parse('before_done');
      expect(s.status, SessionStatus.dashboardBeforeDone);
      expect(s.nextStep, CaptureStep.pump);
      expect(s.evidenceUploaded, {CaptureStep.dashboardBefore});
    });

    test('pump → dashboard after is next; values become integers', () {
      final s = parse('pump_done');
      expect(s.nextStep, CaptureStep.dashboardAfter);
      expect(s.evidenceUploaded, {
        CaptureStep.dashboardBefore,
        CaptureStep.pump,
      });
      expect(s.fuelType, FuelType.gasoline95);
      expect(s.litersMl, 44720);
      expect(s.unitPriceMilli, 2330);
      expect(s.totalHalalas, 10420);
      expect(s.carTankCapacityMlSnapshot, 60000);
    });

    test('after → ready to complete, with the tank level in ml', () {
      final s = parse('after_done');
      expect(s.readyToComplete, isTrue);
      expect(s.nextStep, isNull);
      expect(s.tankLevelMl, 45000);
      expect(s.evidenceUploaded.length, 3);
    });
  });

  group('readings', () {
    test('present: odometer, D.T.E. and QR', () {
      final r = parse('before_done').readings;
      expect(r.before!.odometerKm, 152340);
      expect(r.before!.dteKm, 80);
      expect(r.before!.qrValue, 'ciro-fuel:car:04A2');
      expect(r.after, isNull);
    });

    test('absent → empty', () {
      expect(parse('before_done_no_readings').readings, SessionReadings.empty);
    });

    test('after without D.T.E. keeps null', () {
      final r = parse('after_done').readings;
      expect(r.before!.dteKm, isNull);
      expect(r.after!.dteKm, 610);
    });

    test('provisional skip and pump-entry fields', () {
      final r = parse('skipped').readings;
      expect(r.beforeSkipped, isTrue);
      expect(r.afterSkipped, isFalse);
      expect(r.pumpEnteredByOwner, isTrue);
    });
  });

  group('accepted', () {
    test('authoritative price and calculated total', () {
      final s = parse('accepted_no_tx');
      expect(s.status, SessionStatus.accepted);
      expect(s.publishedPriceMilli, 2330);
      expect(s.calculatedTotalHalalas, 10420);
      expect(s.payment, isNull);
      expect(s.stationFuelTypesSnapshot, {
        FuelType.gasoline91,
        FuelType.gasoline95,
      });
      expect(s.completedAt, isNotNull);
    });

    for (final (name, status) in [
      ('accepted_tx_pending', PaymentStatus.pending),
      ('accepted_tx_processing', PaymentStatus.processing),
      ('accepted_tx_completed', PaymentStatus.completed),
      ('accepted_tx_canceled', PaymentStatus.canceled),
    ]) {
      test('fuelTransaction $status', () {
        final p = parse(name).payment!;
        expect(p.status, status);
        expect(p.transactionId, 't1');
        expect(p.amountHalalas, 10420);
        expect(p.failureReason, isNull);
      });
    }

    test('failed with each reason and without one', () {
      expect(
        parse('accepted_tx_failed_insufficient').payment!.failureReason,
        PaymentFailureReason.insufficientBalance,
      );
      expect(
        parse('accepted_tx_failed_transfer').payment!.failureReason,
        PaymentFailureReason.transferError,
      );
      expect(
        parse('accepted_tx_failed_no_reason').payment!.failureReason,
        PaymentFailureReason.unknown,
      );
    });

    test('the transaction row mirrors the session', () {
      final t = FuelSessionModel.transactionOf(parse('accepted_tx_completed'))!;
      expect(t.verificationId, 'v1');
      expect(t.ownerId, 'o1');
      expect(t.carId, 'c1');
      expect(t.driverId, 'd1');
      expect(t.stationId, 'st1');
      expect(t.litersMl, 44720);
      expect(t.amountHalalas, 10420);
      expect(t.status, PaymentStatus.completed);
      expect(FuelSessionModel.transactionOf(parse('accepted_no_tx')), isNull);
    });
  });

  group('rejected, expired, canceled', () {
    test('every reason, the API.md ones included', () {
      final s = parse('rejected_all');
      expect(s.status, SessionStatus.rejected);
      expect(s.rejectionReasons, RejectionReason.values);
      expect(s.nextStep, isNull);
      expect(s.isFinal, isTrue);
    });

    test('an unknown reason is dropped, the rest stay', () {
      expect(parse('rejected_unknown_reason').rejectionReasons, [
        RejectionReason.unitPriceMismatch,
      ]);
    });

    test('expired and canceled are final', () {
      expect(parse('expired').status, SessionStatus.expired);
      expect(parse('canceled').status, SessionStatus.canceled);
      expect(parse('expired').isOpen, isFalse);
    });
  });

  group('unknown values never throw', () {
    test('an unknown status → null', () {
      expect(FuelSessionModel.fromJson(load('unknown_status')), isNull);
    });

    test('an unknown payment status → no payment', () {
      final s = parse('unknown_payment_status');
      expect(s.status, SessionStatus.accepted);
      expect(s.payment, isNull);
    });

    test('an empty body → null', () {
      expect(FuelSessionModel.fromJson(const {}), isNull);
    });
  });

  group('GET /payment-verification/active', () {
    test('data: null means no open session', () {
      final body = load('active_null');
      expect(body['data'], isNull);
    });

    test('data present parses as a session', () {
      expect(parse('before_done').isOpen, isTrue);
    });
  });

  group('the active-session row', () {
    test('round-trips the session, the car and the station', () {
      final raw = load('before_done');
      final s = FuelSessionModel.fromJson(raw)!;
      final car = Car(
        id: 'c1',
        ownerId: 'o1',
        relation: CarRelation.owner,
        brand: 'Toyota',
        model: 'Camry',
        licensePlate: 'ABC1234',
        vehicleCategory: VehicleCategory.sedan,
        fuelType: FuelType.gasoline95,
        tankCapacityMl: 60000,
        hasTag: true,
        updatedAt: DateTime.utc(2026),
      );
      const station = Station(
        id: 'st1',
        name: 'Ciro Station',
        address: 'Riyadh',
        lat: 24.7,
        lng: 46.7,
        fuelTypes: {FuelType.gasoline95},
        isActive: true,
      );
      final row = FuelSessionModel.toActiveRow(
        raw,
        s,
        car: car,
        station: station,
        startedByOwner: true,
      );
      expect(row['status'], 'dashboard-before-fueling');
      expect(row['started_by_owner'], 1);
      final back = FuelSessionModel.fromActiveRow(row)!;
      expect(back.session, s);
      expect(back.car!.id, 'c1');
      expect(back.car!.brand, 'Toyota');
      expect(back.station, station);
    });

    test('a row with no car or station gives an id-only header', () {
      final raw = load('start_plain');
      final s = FuelSessionModel.fromJson(raw)!;
      final row = FuelSessionModel.toActiveRow(
        raw,
        s,
        car: null,
        station: null,
        startedByOwner: false,
      );
      final back = FuelSessionModel.fromActiveRow(row)!;
      expect(back.car, isNull);
      expect(back.station, isNull);
    });
  });
}
