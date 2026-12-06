import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/liters_display.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('read value keeps its decimals', () {
    test('44.72 stays 44.72', () {
      expect(LitersDisplay.format(44720, decimals: 2), '44.72');
    });
    test('30.000 stays 30.000', () {
      expect(LitersDisplay.format(30000, decimals: 3), '30.000');
    });
    test('44.7 with one decimal', () {
      expect(LitersDisplay.format(44700, decimals: 1), '44.7');
    });
    test('small values keep their leading zeros', () {
      expect(LitersDisplay.format(5, decimals: 3), '0.005');
      expect(LitersDisplay.format(5000, decimals: 2), '5.00');
    });
  });

  group('server value (no decimals known)', () {
    test('3 decimals when ml % 10 != 0', () {
      expect(LitersDisplay.format(44723), '44.723');
      expect(LitersDisplay.format(1), '0.001');
    });
    test('2 decimals otherwise', () {
      expect(LitersDisplay.format(44720), '44.72');
      expect(LitersDisplay.format(30000), '30.00');
      expect(LitersDisplay.format(0), '0.00');
    });
  });

  test('never rounds', () {
    expect(LitersDisplay.format(44729, decimals: 2), '44.72');
  });
}
