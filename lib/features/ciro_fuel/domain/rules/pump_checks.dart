import '../entities/fuel_enums.dart';
import '../entities/fuel_prices.dart';
import '../entities/readings.dart';
import '../entities/station.dart';

/// The backend's total: `(ml × milli + 5000) ~/ 10000` halalas.
int totalHalalasFor(int litersMl, int unitPriceMilli) =>
    (litersMl * unitPriceMilli + 5000) ~/ 10000;

/// Warnings for a locked pump reading (FR-042). None blocks Continue; each
/// predicts that the payment will probably be rejected.
class PumpChecks {
  const PumpChecks._();

  /// A missing [station] or [prices] skips the checks that need it.
  static Set<PumpWarning> warnings(
    PumpReading r, {
    required FuelType carFuel,
    required int tankCapacityMl,
    Station? station,
    FuelPrices? prices,
  }) {
    final published = prices?.priceMilli[carFuel];
    return {
      if (station != null && !station.fuelTypes.contains(carFuel))
        PumpWarning.stationFuelUnsupported,
      if (r.litersMl > tankCapacityMl) PumpWarning.litersOverTank,
      if (published != null && r.unitPriceMilli != published)
        PumpWarning.priceMismatch,
      if (r.totalHalalas !=
          totalHalalasFor(r.litersMl, published ?? r.unitPriceMilli))
        PumpWarning.totalMismatch,
    };
  }
}
