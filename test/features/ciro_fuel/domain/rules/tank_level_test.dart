import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/tank_level.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a 60 L tank', () {
    expect(tankLevelMl(GaugePosition.empty, 60000), 0);
    expect(tankLevelMl(GaugePosition.quarter, 60000), 15000);
    expect(tankLevelMl(GaugePosition.half, 60000), 30000);
    expect(tankLevelMl(GaugePosition.threeQuarters, 60000), 45000);
    expect(tankLevelMl(GaugePosition.full, 60000), 60000);
  });

  test('55.5 L rounds to a whole milliliter and never exceeds the tank', () {
    expect(tankLevelMl(GaugePosition.quarter, 55500), 13875);
    expect(tankLevelMl(GaugePosition.threeQuarters, 55555), 41666);
    for (final p in GaugePosition.values) {
      expect(tankLevelMl(p, 55555), lessThanOrEqualTo(55555));
    }
  });
}
