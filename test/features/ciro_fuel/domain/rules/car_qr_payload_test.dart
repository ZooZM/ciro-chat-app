import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/car_qr_payload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ciro-fuel:car:<id> is accepted and upper-cased', () {
    expect(parseCarQrPayload('ciro-fuel:car:04a23b1c5d6e80'), '04A23B1C5D6E80');
    expect(parseCarQrPayload('CIRO-FUEL:CAR:04A23B1C'), '04A23B1C');
    expect(parseCarQrPayload('  ciro-fuel:car:1a2b3c4d \n'), '1A2B3C4D');
  });

  test('a bare 8–32 hex id is accepted', () {
    expect(parseCarQrPayload('1a2b3c4d'), '1A2B3C4D');
    expect(parseCarQrPayload('A' * 32), 'A' * 32);
  });

  test('URLs, short ids and other text give null', () {
    for (final s in [
      'https://example.com/car/04A23B1C',
      '04A23B1',
      'A' * 33,
      'ciro-fuel:car:',
      'ciro-fuel:car:xyz',
      'ciro-fuel:wallet:04A23B1C',
      'hello world',
      '',
      null,
    ]) {
      expect(parseCarQrPayload(s), isNull, reason: '$s');
    }
  });
}
