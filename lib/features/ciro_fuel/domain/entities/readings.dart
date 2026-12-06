import 'package:equatable/equatable.dart';

/// What the driver's camera read from the dashboard (data-model §3.4).
class DashboardReading extends Equatable {
  const DashboardReading({
    required this.odometerKm,
    this.dteKm,
    this.qrValue,
    this.ocrRaw = '',
  });

  final int odometerKm;
  final int? dteKm;

  /// The car QR code found in the same frame (dashboard-before only).
  final String? qrValue;

  /// The recognised text of the locked frame, at most 4,000 characters.
  final String ocrRaw;

  @override
  List<Object?> get props => [odometerKm, dteKm, qrValue, ocrRaw];
}

/// What the camera read from the pump display.
class PumpReading extends Equatable {
  const PumpReading({
    required this.litersMl,
    required this.litersDecimals,
    required this.unitPriceMilli,
    required this.totalHalalas,
    this.ocrRaw = '',
  });

  final int litersMl;

  /// 1–3: the decimals shown on the pump (FR-004). `44.72` → 2, `30.000` → 3.
  final int litersDecimals;
  final int unitPriceMilli;
  final int totalHalalas;
  final String ocrRaw;

  @override
  List<Object?> get props => [
    litersMl,
    litersDecimals,
    unitPriceMilli,
    totalHalalas,
    ocrRaw,
  ];
}

/// The evidence JPEG, local until the step is accepted.
class EvidencePhoto extends Equatable {
  const EvidencePhoto({
    required this.filePath,
    required this.ocrRaw,
    required this.capturedAt,
  });

  final String filePath;

  /// At most 4,000 characters.
  final String ocrRaw;
  final DateTime capturedAt;

  @override
  List<Object?> get props => [filePath, ocrRaw, capturedAt];
}

/// The readings the server holds for a session.
class SessionReadings extends Equatable {
  const SessionReadings({
    this.before,
    this.after,
    this.beforeSkipped = false,
    this.afterSkipped = false,
    this.pumpEnteredByOwner = false,
    this.skippedBeforeAt,
    this.skippedAfterAt,
    this.pumpEnteredAt,
  });

  static const SessionReadings empty = SessionReadings();

  final DashboardReading? before;
  final DashboardReading? after;
  final bool beforeSkipped;
  final bool afterSkipped;
  final bool pumpEnteredByOwner;
  final DateTime? skippedBeforeAt;
  final DateTime? skippedAfterAt;
  final DateTime? pumpEnteredAt;

  @override
  List<Object?> get props => [
    before,
    after,
    beforeSkipped,
    afterSkipped,
    pumpEnteredByOwner,
    skippedBeforeAt,
    skippedAfterAt,
    pumpEnteredAt,
  ];
}
