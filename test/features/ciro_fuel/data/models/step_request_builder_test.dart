import 'package:ciro_chat_app/features/ciro_fuel/data/models/step_request_builder.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  EvidencePhoto photo([String raw = 'ODO 152340']) => EvidencePhoto(
    filePath: '/tmp/e.jpg',
    ocrRaw: raw,
    capturedAt: DateTime(2026),
  );

  group('dashboard before', () {
    test('has the file name, odometer, D.T.E. and QR when found', () {
      final r = StepRequestBuilder.dashboardBefore(
        's1',
        const DashboardReading(odometerKm: 152340, dteKm: 80, qrValue: 'CAR-1'),
        photo(),
      );
      expect(r.path, '/payment-verification/s1/dashboard-before');
      expect(r.filename, 'dashboard-before.jpg');
      expect(r.filePath, '/tmp/e.jpg');
      expect(r.fields, {
        'odometerKm': '152340',
        'distanceToEmptyKm': '80',
        'dashboardQrValue': 'CAR-1',
        'ocrRaw': 'ODO 152340',
      });
    });

    test('D.T.E. and QR are left out when not read', () {
      final r = StepRequestBuilder.dashboardBefore(
        's1',
        const DashboardReading(odometerKm: 10),
        photo(),
      );
      expect(r.fields.keys, unorderedEquals(['odometerKm', 'ocrRaw']));
    });

    test('ocrRaw is cut to 4,000 characters', () {
      final r = StepRequestBuilder.dashboardBefore(
        's1',
        const DashboardReading(odometerKm: 10),
        photo('x' * 5000),
      );
      expect(r.fields['ocrRaw']!.length, 4000);
    });
  });

  group('dashboard after', () {
    test('has a 3-decimal tank level and never a QR value', () {
      final r = StepRequestBuilder.dashboardAfter(
        's1',
        const DashboardReading(odometerKm: 152400, dteKm: 520, qrValue: 'X'),
        45000,
        photo(),
      );
      expect(r.path, '/payment-verification/s1/dashboard-after');
      expect(r.fields['currentTankLevelLiters'], '45.000');
      expect(r.fields['odometerKm'], '152400');
      expect(r.fields['distanceToEmptyKm'], '520');
      expect(r.fields.containsKey('dashboardQrValue'), isFalse);
      expect(r.fields.containsKey('ocrRaw'), isTrue);
    });
  });

  group('pump', () {
    const reading = PumpReading(
      litersMl: 44720,
      litersDecimals: 2,
      unitPriceMilli: 2330,
      totalHalalas: 10420,
    );

    test('always sends the car fuel type, liters, price and total', () {
      final r = StepRequestBuilder.pumpReading(
        's1',
        reading,
        FuelType.gasoline95,
        photo(),
      );
      expect(r.path, '/payment-verification/s1/pump-reading');
      expect(r.filename, 'pump-reading.jpg');
      expect(r.fields, {
        'fuelType': 'gasoline_95',
        'liters': '44.72',
        'unitPrice': '2.33',
        'totalAmount': '104.20',
        'ocrRaw': 'ODO 152340',
      });
    });

    test(
      'a price that is not whole halalas throws before anything is built',
      () {
        expect(
          () => StepRequestBuilder.pumpReading(
            's1',
            const PumpReading(
              litersMl: 44720,
              litersDecimals: 2,
              unitPriceMilli: 2335,
              totalHalalas: 10420,
            ),
            FuelType.diesel,
            photo(),
          ),
          throwsA(
            isA<FuelFailure>().having(
              (f) => f.code,
              'code',
              FuelErrorCode.imageRejected,
            ),
          ),
        );
      },
    );
  });
}
