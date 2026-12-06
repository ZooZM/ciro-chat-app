import '../entities/readings.dart';

class OdometerCheck {
  const OdometerCheck._();

  /// True when both readings exist and the odometer went down (FR-046).
  /// Skipped (false) when either step was skipped.
  static bool looksMisread(DashboardReading? before, DashboardReading? after) =>
      before != null && after != null && after.odometerKm < before.odometerKm;
}
