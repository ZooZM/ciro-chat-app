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

/// Builds the three step requests from locked readings. Money goes out as
/// strings built from integers (R20); nothing here touches a `double`.
class StepRequestBuilder {
  const StepRequestBuilder._();

  static const maxOcrRawLength = 4000;

  static StepRequest dashboardBefore(
    String sessionId,
    DashboardReading reading,
    EvidencePhoto evidence,
  ) => StepRequest(
    path: '/payment-verification/$sessionId/dashboard-before',
    filePath: evidence.filePath,
    filename: 'dashboard-before.jpg',
    fields: {
      'odometerKm': '${reading.odometerKm}',
      if (reading.dteKm != null) 'distanceToEmptyKm': '${reading.dteKm}',
      if (reading.qrValue != null && reading.qrValue!.isNotEmpty)
        'dashboardQrValue': reading.qrValue!,
      'ocrRaw': _ocr(evidence, reading.ocrRaw),
    },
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
        'ocrRaw': _ocr(evidence, reading.ocrRaw),
      },
    );
  }

  /// [tankLevelMl] comes from the gauge position and the car's tank.
  static StepRequest dashboardAfter(
    String sessionId,
    DashboardReading reading,
    int tankLevelMl,
    EvidencePhoto evidence,
  ) => StepRequest(
    path: '/payment-verification/$sessionId/dashboard-after',
    filePath: evidence.filePath,
    filename: 'dashboard-after.jpg',
    fields: {
      'currentTankLevelLiters': FuelUnits.mlToWire3(tankLevelMl),
      'odometerKm': '${reading.odometerKm}',
      if (reading.dteKm != null) 'distanceToEmptyKm': '${reading.dteKm}',
      'ocrRaw': _ocr(evidence, reading.ocrRaw),
    },
  );

  static String _ocr(EvidencePhoto evidence, String fallback) {
    final raw = evidence.ocrRaw.isNotEmpty ? evidence.ocrRaw : fallback;
    return raw.length <= maxOcrRawLength
        ? raw
        : raw.substring(0, maxOcrRawLength);
  }
}
