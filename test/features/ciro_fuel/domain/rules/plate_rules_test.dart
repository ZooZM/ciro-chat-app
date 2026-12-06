import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/plate_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  PlateResult v(String s) => PlateRules.validate(s);

  test('Latin plate', () {
    final r = v('ABD1234');
    expect(r.isValid, isTrue);
    expect(r.normalized, 'ABD1234');
    expect(r.script, PlateScript.latin);
  });

  test('lower case and spaces are fixed', () {
    expect(v('abd 1234').normalized, 'ABD1234');
    expect(v('  a b d  12 ').normalized, 'ABD12');
  });

  test('Arabic letters with Arabic-Indic or ASCII digits', () {
    final a = v('أبد١٢٣٤');
    final b = v('أبد1234');
    expect(a.isValid, isTrue);
    expect(a.script, PlateScript.arabic);
    expect(a.normalized, 'أبد1234');
    expect(b.normalized, 'أبد1234');
  });

  test('1 to 4 digits are accepted, 0 and 5 are not', () {
    expect(v('ABD1').isValid, isTrue);
    expect(v('ABD12345').error, PlateError.invalid);
    expect(v('ABD').error, PlateError.invalid);
  });

  for (final letter in ['C', 'F', 'I', 'M', 'O', 'P', 'Q', 'W', 'Y']) {
    test('the letter $letter is not on a KSA plate', () {
      expect(v('AB${letter}1234').error, PlateError.invalid);
    });
  }

  test('mixed Latin and Arabic letters get the mixed-script error', () {
    expect(v('ABد1234').error, PlateError.mixedScripts);
    expect(v('أبD1234').error, PlateError.mixedScripts);
  });

  test('Latin letters with Arabic digits are mixed scripts too', () {
    expect(v('ABD١٢٣٤').error, PlateError.mixedScripts);
  });

  test('empty input', () {
    expect(v('').error, PlateError.empty);
    expect(v('   ').error, PlateError.empty);
  });

  test('symbols are invalid', () {
    expect(v('AB-1234').error, PlateError.invalid);
  });
}
