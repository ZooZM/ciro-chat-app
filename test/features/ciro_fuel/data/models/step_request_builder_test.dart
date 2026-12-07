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

  // API.md §9.2: each step sends its DTO's fields and nothing else (a field
  // the server doesn't know is a 400).
  group('dashboard before', () {
    test('is the file alone: the readings stay on the phone', () {
      final r = StepRequestBuilder.dashboardBefore('s1', photo());
      expect(r.path, '/payment-verification/s1/dashboard-before');
      expect(r.filename, 'dashboard-before.jpg');
      expect(r.filePath, '/tmp/e.jpg');
      expect(r.fields, isEmpty);
    });
  });

  group('dashboard after', () {
    test('is the file and the level before fueling, 3 decimals', () {
      final r = StepRequestBuilder.dashboardAfter('s1', 45000, photo());
      expect(r.path, '/payment-verification/s1/dashboard-after');
      expect(r.filename, 'dashboard-after.jpg');
      expect(r.fields, {'currentTankLevelLiters': '45.000'});
    });

    test('an empty tank is 0.000', () {
      final r = StepRequestBuilder.dashboardAfter('s1', 0, photo());
      expect(r.fields, {'currentTankLevelLiters': '0.000'});
    });
  });

  group('pump', () {
    const reading = PumpReading(
      litersMl: 44720,
      litersDecimals: 2,
      unitPriceMilli: 2330,
      totalHalalas: 10420,
    );

    test('sends the car fuel type, liters, price and total only', () {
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
