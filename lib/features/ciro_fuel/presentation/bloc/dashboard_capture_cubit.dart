import 'dart:ui' show Size;

import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/rules/odometer_check.dart';
import '../../domain/rules/tank_level.dart';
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
    this._repository,
    @factoryParam this.mode,
    @factoryParam this.sessionId,
  ) : super(camera, feedback);

  final DashboardReader _reader;
  final FuelSessionRepository _repository;
  StartedSession? _context;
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

  @override
  Future<void> start(Size previewSize) async {
    // The car, the earlier readings and the tank, from the cache.
    _context = await _repository.cachedActive();
    return super.start(previewSize);
  }

  @override
  CaptureLocked<DashboardReading> buildLocked(
    DashboardReading reading,
    EvidencePhoto evidence,
  ) => CaptureLocked<DashboardReading>(
    reading: reading,
    evidence: evidence,
    warnings: {
      if (mode == DashboardCaptureMode.after &&
          OdometerCheck.looksMisread(
            _context?.session.readings.before,
            reading,
          ))
        PumpWarning.odometerDrop,
    },
  );

  /// The car's tank, for turning a gauge position into liters.
  int? get _tankMl =>
      _context?.car?.tankCapacityMl ??
      _context?.session.carTankCapacityMlSnapshot;

  /// The tank level before fueling, picked at step 1 on this phone.
  int? get _levelBeforeMl => _context?.tankLevelBeforeMl;

  /// The gauge is picked at step 1 (before fueling: the server checks the
  /// liters against the space left, API.md §9.2). Step 3 asks only when this
  /// phone has no level from step 1.
  bool get needsGauge =>
      mode == DashboardCaptureMode.before || _levelBeforeMl == null;

  /// The driver picks where the fuel gauge stands.
  void pickGauge(GaugePosition position) {
    final s = state;
    if (!needsGauge || s is! CaptureLocked<DashboardReading>) return;
    emit(s.copyWith(gauge: position));
  }

  /// Continue. Before: keeps the picked level, then sends the step. After:
  /// sends the step with the level from step 1 and then `complete` in one
  /// action (FR-047); when only `complete` failed, Finish calls `complete`
  /// and nothing else.
  Future<void> submit() async {
    final s = state;
    if (s is! CaptureLocked<DashboardReading>) return;
    final after = mode == DashboardCaptureMode.after;
    if (needsGauge && s.gauge == null && !s.stepSent) return;
    await submitWith((locked) async {
      if (!locked.stepSent) {
        final tank = _tankMl;
        final level = locked.gauge != null && tank != null
            ? tankLevelMl(locked.gauge!, tank)
            : _levelBeforeMl;
        if (level == null) {
          return left<FuelFailure, Object?>(
            const FuelFailure(FuelErrorCode.carIncomplete),
          );
        }
        if (!after) {
          await _repository.saveTankLevelBefore(sessionId, level);
          return _repository.sendDashboardBefore(
            sessionId,
            locked.reading,
            locked.evidence,
          );
        }
        final sent = await _repository.sendDashboardAfter(
          sessionId,
          locked.reading,
          level,
          locked.evidence,
        );
        if (sent.isLeft()) return sent;
        final now = state;
        if (now is CaptureLocked<DashboardReading>) {
          emit(now.copyWith(stepSent: true));
        }
      }
      return _repository.complete(sessionId);
    });
  }
}
