import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/car_input_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('tank capacity', () {
    test('a whole number of liters', () {
      expect(CarInputRules.parseLiters('60').value, 60000);
    });

    test('up to 3 decimals', () {
      expect(CarInputRules.parseLiters('45.5').value, 45500);
      expect(CarInputRules.parseLiters('0.001').value, 1);
      expect(CarInputRules.parseLiters('60.125').value, 60125);
      expect(CarInputRules.parseLiters('60.1234').error, 'decimals');
    });

    test('Arabic-Indic digits and the Arabic decimal separator', () {
      expect(CarInputRules.parseLiters('٦٠').value, 60000);
      expect(CarInputRules.parseLiters('٤٥٫٥').value, 45500);
    });

    test('more than 0 and at most 300', () {
      expect(CarInputRules.parseLiters('0').error, 'tank_range');
      expect(CarInputRules.parseLiters('0.000').error, 'tank_range');
      expect(CarInputRules.parseLiters('300').value, 300000);
      expect(CarInputRules.parseLiters('300.001').error, 'tank_range');
      expect(CarInputRules.parseLiters('301').error, 'tank_range');
    });

    test('empty and non-numbers', () {
      expect(CarInputRules.parseLiters('').error, 'required');
      expect(CarInputRules.parseLiters('abc').error, 'invalid');
      expect(CarInputRules.parseLiters('-5').error, 'invalid');
      expect(CarInputRules.parseLiters('1.2.3').error, 'invalid');
    });
  });

  group('total km', () {
    test('a whole number from 0 to 1,999,999', () {
      expect(CarInputRules.parseKm('0').value, 0);
      expect(CarInputRules.parseKm('152000').value, 152000);
      expect(CarInputRules.parseKm('1999999').value, 1999999);
      expect(CarInputRules.parseKm('2000000').error, 'km_range');
    });

    test('Arabic-Indic digits', () {
      expect(CarInputRules.parseKm('١٥٢٠٠٠').value, 152000);
    });

    test('no decimals, no signs, not empty', () {
      expect(CarInputRules.parseKm('10.5').error, 'km_invalid');
      expect(CarInputRules.parseKm('-1').error, 'km_invalid');
      expect(CarInputRules.parseKm('').error, 'required');
    });
  });
}
