import '../entities/fuel_enums.dart';

/// The liters left in the tank for a gauge position (FR-045). Never above the
/// capacity.
int tankLevelMl(GaugePosition position, int capacityMl) {
  final ml = position.levelMl(capacityMl);
  return ml > capacityMl ? capacityMl : ml;
}
