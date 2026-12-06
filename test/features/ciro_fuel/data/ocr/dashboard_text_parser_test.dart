import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ocr_fixture_loader.dart';

OcrSnapshot snap(List<String> lines) => OcrSnapshot([
      for (var i = 0; i < lines.length; i++)
        OcrLine(lines[i], IntRect(10, 10 + i * 50, 300, 50 + i * 50)),
    ]);

void main() {
  const parser = DashboardTextParser();

  group('fixtures', () {
    final fixtures = loadOcrFixtures('dashboard');
    test('there are at least 40 dashboard fixtures', () {
      expect(fixtures.length, greaterThanOrEqualTo(40));
    });
    for (final f in fixtures) {
      test(f.name, () {
        final got = parser.parse(f.snapshot);
        if (f.expected == null) {
          expect(got, isNull, reason: f.source);
        } else {
          expect(got, isNotNull, reason: f.source);
          expect(got!.odometerKm, f.expected!['odometerKm']);
          expect(got.dteKm, f.expected!['dteKm']);
        }
      });
    }
  });

  group('odometer', () {
    test('the ODO label wins over a bigger number', () {
      final c = parser.parse(snap(['ODO 5000 km', '12345678'])); // not whole km
      expect(c?.odometerKm, 5000);
    });

    test('without a label the largest km value is used', () {
      expect(parser.parse(snap(['5 km', '80123 km']))?.odometerKm, 80123);
    });

    test('a single number of 4+ digits is accepted', () {
      expect(parser.parse(snap(['REAR', '8123']))?.odometerKm, 8123);
    });

    test('3-digit unlabelled numbers are not an odometer', () {
      expect(parser.parse(snap(['845'])), isNull);
    });

    test('decimals are not odometers', () {
      expect(parser.parse(snap(['345.6 km'])), isNull);
    });

    test('miles give no candidate and are never converted', () {
      expect(parser.parse(snap(['ODO 94512 mi'])), isNull);
      expect(parser.parse(snap(['94,512 miles'])), isNull);
    });
  });

  group('D.T.E.', () {
    for (final label in ['DTE', 'D.T.E', 'RANGE', 'Rng', 'to empty']) {
      test('label $label', () {
        final c = parser.parse(snap(['ODO 152340 km', '$label 80 km']));
        expect(c?.dteKm, 80);
      });
    }

    test('two unlabelled km values: the smaller one is D.T.E.', () {
      final c = parser.parse(snap(['152340 km', '80 km']));
      expect((c?.odometerKm, c?.dteKm), (152340, 80));
    });

    test('D.T.E. above 1,500 is dropped', () {
      final c = parser.parse(snap(['ODO 152340 km', 'DTE 1501 km']));
      expect(c?.dteKm, isNull);
      expect(c?.odometerKm, 152340);
    });

    test('1,500 is accepted', () {
      final c = parser.parse(snap(['ODO 152340 km', 'DTE 1500 km']));
      expect(c?.dteKm, 1500);
    });
  });

  group('ignored tokens', () {
    for (final noise in [
      '12:45',
      '23°C',
      '45 %',
      '120 km/h',
      '3200 rpm',
      'AVG 8 L/100km',
      'TRIP A 345 km',
      'TRIP B 120 km',
      '120 mph',
    ]) {
      test(noise, () {
        final c = parser.parse(snap(['ODO 152340 km', noise]));
        expect((c?.odometerKm, c?.dteKm), (152340, null));
      });
    }
  });

  test('the odometer range tops out at 1,999,999', () {
    expect(parser.parse(snap(['ODO 1,999,999 km']))?.odometerKm, 1999999);
    expect(parser.parse(snap(['ODO 2,000,000 km'])), isNull);
  });
}
