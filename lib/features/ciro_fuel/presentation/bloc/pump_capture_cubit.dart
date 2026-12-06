import 'dart:ui' show Size;

import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/services/guide_box.dart';
import '../../domain/services/pump_reader.dart';
import 'capture_cubit_base.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

/// Reads liters, unit price and total from the pump display. The fuel type is
/// the car's and is shown read-only: the driver never picks it.
@injectable
class PumpCaptureCubit extends CaptureCubitBase<PumpReading> {
  PumpCaptureCubit(
    ScanCamera camera,
    this._reader,
    ReadingLockFeedback feedback,
    @factoryParam this.sessionId,
    @factoryParam this.carFuelType,
  ) : super(camera, feedback);

  final PumpReader _reader;
  final String sessionId;
  final FuelType carFuelType;

  @override
  Stream<ScanProgress<PumpReading>> startReader(Size previewSize) => _reader
      .start(GuideBox.pump, previewSize: previewSize, sessionId: sessionId);

  @override
  Future<void> stopReader() => _reader.stop();

  @override
  CaptureLocked<PumpReading> buildLocked(
    PumpReading reading,
    EvidencePhoto evidence,
  ) => CaptureLocked<PumpReading>(
    reading: reading,
    evidence: evidence,
    carFuelType: carFuelType,
  );

  /// Stub until T139 (the repository call).
  Future<void> submit() async {}
}
