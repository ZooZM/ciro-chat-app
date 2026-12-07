import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import 'fuel_enum_codec.dart';
import 'fuel_units.dart';

/// A step upload: the JPEG at [filePath] sent as part `file`, plus string
/// [fields] (contracts/rest-api.md §1.3–§1.5).
class StepRequest {
  const StepRequest({
    required this.path,
    required this.filePath,
    required this.filename,
    required this.fields,
  });

  final String path;
  final String filePath;
  final String filename;
  final Map<String, String> fields;
}

/// Builds the three step requests from locked readings (API.md §9.2). Each
/// sends exactly the fields its DTO has: the server refuses any other field
/// with a 400. Money goes out as strings built from integers (R20); nothing
/// here touches a `double`.
class StepRequestBuilder {
  const StepRequestBuilder._();

  /// `file` only. The odometer and range stay on the phone: they feed the
  /// review screen and the odometer check, the server has no field for them.
  static StepRequest dashboardBefore(
    String sessionId,
    EvidencePhoto evidence,
  ) => StepRequest(
    path: '/payment-verification/$sessionId/dashboard-before',
    filePath: evidence.filePath,
    filename: 'dashboard-before.jpg',
    fields: const {},
  );

  /// [carFuelType] is always the car's, never a choice (FR-041).
  static StepRequest pumpReading(
    String sessionId,
    PumpReading reading,
    FuelType carFuelType,
    EvidencePhoto evidence,
  ) {
    // FR-043: a price that is not whole halalas counts as a misread.
    if (!FuelUnits.isWholeHalalas(reading.unitPriceMilli)) {
      throw const FuelFailure(
        FuelErrorCode.imageRejected,
        message: 'unit price is not a whole number of halalas',
      );
    }
    return StepRequest(
      path: '/payment-verification/$sessionId/pump-reading',
      filePath: evidence.filePath,
      filename: 'pump-reading.jpg',
      fields: {
        'fuelType': FuelEnumCodec.fuelTypeToWire(carFuelType),
        'liters': FuelUnits.litersToWire(reading.litersMl),
        'unitPrice': FuelUnits.milliToWire(reading.unitPriceMilli),
        'totalAmount': FuelUnits.halalasToWire(reading.totalHalalas),
      },
    );
  }

  /// `file` and `currentTankLevelLiters`: the level **before** fueling that
  /// the driver picked at step 1, in liters with up to 3 decimals.
  static StepRequest dashboardAfter(
    String sessionId,
    int tankLevelBeforeMl,
    EvidencePhoto evidence,
  ) => StepRequest(
    path: '/payment-verification/$sessionId/dashboard-after',
    filePath: evidence.filePath,
    filename: 'dashboard-after.jpg',
    fields: {'currentTankLevelLiters': FuelUnits.mlToWire3(tankLevelBeforeMl)},
  );
}
