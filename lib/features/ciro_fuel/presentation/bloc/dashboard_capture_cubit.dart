import 'dart:ui' show Size;

import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/services/dashboard_reader.dart';
import '../../domain/services/guide_box.dart';
import 'capture_cubit_base.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

enum DashboardCaptureMode { before, after }

/// Reads the dashboard before and after fueling. [DashboardCaptureMode.before]
/// also looks for the car QR code in the locked frame.
@injectable
class DashboardCaptureCubit extends CaptureCubitBase<DashboardReading> {
  DashboardCaptureCubit(
    ScanCamera camera,
    this._reader,
    ReadingLockFeedback feedback,
    @factoryParam this.mode,
    @factoryParam this.sessionId,
  ) : super(camera, feedback);

  final DashboardReader _reader;
  final DashboardCaptureMode mode;
  final String sessionId;

  String get step => mode == DashboardCaptureMode.before
      ? 'dashboard-before'
      : 'dashboard-after';

  @override
  Stream<ScanProgress<DashboardReading>> startReader(Size previewSize) =>
      _reader.start(
        GuideBox.dashboard,
        previewSize: previewSize,
        readQr: mode == DashboardCaptureMode.before,
        sessionId: sessionId,
        step: step,
      );

  @override
  Future<void> stopReader() => _reader.stop();

  /// Dashboard-after: the driver picks where the fuel gauge stands.
  void pickGauge(GaugePosition position) {
    final s = state;
    if (mode != DashboardCaptureMode.after ||
        s is! CaptureLocked<DashboardReading>) {
      return;
    }
    emit(s.copyWith(gauge: position));
  }

  /// Stub until T139 (the repository call).
  Future<void> submit() async {}
}
