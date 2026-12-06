import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import 'capture_state.dart';
import 'reading_lock_feedback.dart';

/// Shared life cycle of a capture step (contracts/smart-camera.md §5): the
/// camera, the 10 s read timer, attempts, Rescan, torch and clean-up. There is
/// **no action that sets a value**: the reading only comes from the reader.
abstract class CaptureCubitBase<R> extends Cubit<CaptureState> {
  CaptureCubitBase(this.camera, this.feedback)
    : super(const CaptureInitializing());

  final ScanCamera camera;
  final ReadingLockFeedback feedback;

  /// 10 s from each scan start with no lock → read failed.
  @visibleForTesting
  Duration readTimeout = const Duration(seconds: 10);

  /// Turns on once B-23 ships (T233); until then "ask the owner" stays off.
  bool ownerRequestsEnabled = false;

  /// Called when the session changed under this step (a 409, 410 or 404, or a
  /// step that went through). The session host reloads the session.
  VoidCallback? onSessionChanged;

  /// Attempts that ended without a lock. Lives here, so it resets with the
  /// step (FR-026).
  int attempts = 0;

  StreamSubscription<ScanProgress<R>>? _sub;
  Timer? _timer;
  Size? _previewSize;
  bool _torchOn = false;
  bool _resumeScan = false;
  bool _resumeCameraOnly = false;
  EvidencePhoto? _evidence;
  bool _evidenceHandedOff = false;

  /// Starts the reader for this step.
  Stream<ScanProgress<R>> startReader(Size previewSize);

  Future<void> stopReader();

  /// The state shown once the reader locked. Subclasses add warnings here.
  CaptureLocked<R> buildLocked(R reading, EvidencePhoto evidence) =>
      CaptureLocked<R>(reading: reading, evidence: evidence);

  /// Opens the camera and starts the first scan.
  Future<void> start(Size previewSize) async {
    _previewSize = previewSize;
    emit(const CaptureInitializing());
    await _beginScan();
  }

  Future<void> _beginScan() async {
    final size = _previewSize;
    if (size == null || isClosed) return;
    final permission = await camera.requestPermission();
    if (isClosed) return;
    if (permission != CameraPermissionResult.granted) {
      emit(
        CapturePermissionDenied(
          permanently: permission == CameraPermissionResult.permanentlyDenied,
        ),
      );
      return;
    }
    try {
      await camera.open();
    } on CameraAccessDenied catch (e) {
      if (!isClosed) emit(CapturePermissionDenied(permanently: e.permanently));
      return;
    } catch (e) {
      debugPrint('[Capture] camera failed: $e');
      if (!isClosed) emit(const CaptureError(FuelErrorCode.cameraUnavailable));
      return;
    }
    if (isClosed) return;
    emit(CaptureScanning(torchOn: _torchOn));
    _timer?.cancel();
    _timer = Timer(readTimeout, _onTimeout);
    var lockedOnce = false;
    await _sub?.cancel();
    _sub = startReader(size).listen(
      (p) async {
        if (isClosed) return;
        final locked = p.locked;
        if (locked == null) {
          emit(CaptureScanning(fields: p.fields, torchOn: _torchOn));
          return;
        }
        if (lockedOnce) return;
        lockedOnce = true;
        _timer?.cancel();
        final evidence = p.evidence!;
        _evidence = evidence;
        emit(buildLocked(locked, evidence));
        unawaited(feedback.lock());
        // The camera is not needed while the driver checks the values.
        _torchOn = false;
        try {
          await camera.close();
        } catch (e) {
          debugPrint('[Capture] camera close after lock: $e');
        }
      },
      onError: (Object e) {
        debugPrint('[Capture] reader error: $e');
        _timer?.cancel();
        if (!isClosed) emit(const CaptureError(FuelErrorCode.ocrUnavailable));
      },
    );
  }

  Future<void> _onTimeout() async {
    if (isClosed || state is! CaptureScanning) return;
    attempts++;
    await _stopScan();
    if (isClosed) return;
    emit(
      CaptureReadFailed(
        attempts: attempts,
        canAskOwner: attempts >= 3 && ownerRequestsEnabled,
      ),
    );
  }

  Future<void> _stopScan() async {
    _timer?.cancel();
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    await stopReader();
  }

  /// Drops the locked values (and the photo) and reads again.
  Future<void> rescan() async {
    final s = state;
    if (s is! CaptureLocked<R> && s is! CaptureReadFailed) return;
    await _deleteEvidence();
    emit(const CaptureInitializing());
    await _beginScan();
  }

  /// Tries again after a permission or camera failure.
  Future<void> retry() async {
    final s = state;
    if (s is! CaptureError && s is! CapturePermissionDenied) return;
    emit(const CaptureInitializing());
    await _beginScan();
  }

  Future<void> toggleTorch() async {
    final s = state;
    if (s is! CaptureScanning) return;
    _torchOn = !s.torchOn;
    try {
      await camera.setTorch(_torchOn);
    } catch (e) {
      debugPrint('[Capture] torch: $e');
      _torchOn = s.torchOn;
      return;
    }
    emit(CaptureScanning(fields: s.fields, torchOn: _torchOn));
  }

  /// The screen is going to the background: release the camera.
  Future<void> onAppInactive() async {
    final s = state;
    _resumeScan = s is CaptureInitializing || s is CaptureScanning;
    _resumeCameraOnly = s is CaptureReadFailed;
    if (!_resumeScan && !_resumeCameraOnly) return;
    await _stopScan();
    _torchOn = false;
    try {
      await camera.close();
    } catch (e) {
      debugPrint('[Capture] camera close on inactive: $e');
    }
  }

  Future<void> onAppResumed() async {
    if (_resumeScan) {
      _resumeScan = false;
      emit(const CaptureInitializing());
      await _beginScan();
    } else if (_resumeCameraOnly) {
      _resumeCameraOnly = false;
      try {
        await camera.open();
      } catch (e) {
        if (!isClosed) {
          emit(const CaptureError(FuelErrorCode.cameraUnavailable));
        }
      }
    }
  }

  /// Sends the locked values with [send] (online only, FR-006). Success leaves
  /// the state at "sending" until the session host swaps this step out;
  /// a failure keeps the values and the photo so Continue can be tried again.
  /// Nothing is retried or queued (SC-011).
  @protected
  Future<void> submitWith(
    Future<Either<FuelFailure, Object?>> Function(CaptureLocked<R> locked) send,
  ) async {
    final s = state;
    if (s is! CaptureLocked<R> || s.submit is SubmitSending) return;
    emit(s.copyWith(submit: const SubmitSending()));
    final result = await send(s);
    if (isClosed) return;
    final now = state;
    result.match(
      (f) {
        if (now is CaptureLocked<R>) {
          emit(now.copyWith(submit: SubmitFailed(f.code)));
        }
        if (f.code == FuelErrorCode.stepOutOfOrder ||
            f.code == FuelErrorCode.sessionExpired ||
            f.code == FuelErrorCode.notFound) {
          onSessionChanged?.call();
        }
      },
      (_) {
        evidenceHandedOff();
        onSessionChanged?.call();
      },
    );
  }

  /// Marks the evidence as handed to the repository, so closing the Cubit
  /// does not delete it (the repository deletes it once the step is accepted).
  @protected
  void evidenceHandedOff() => _evidenceHandedOff = true;

  Future<void> _deleteEvidence() async {
    final e = _evidence;
    _evidence = null;
    if (e == null) return;
    try {
      final f = File(e.filePath);
      if (f.existsSync()) await f.delete();
    } catch (err) {
      debugPrint('[Capture] delete evidence: $err');
    }
  }

  @override
  Future<void> close() async {
    // The six steps of contracts/smart-camera.md §5, in order.
    try {
      await _sub?.cancel(); // 1
      _sub = null;
    } catch (e) {
      debugPrint('[Capture] close/1: $e');
    }
    try {
      await stopReader(); // 2
    } catch (e) {
      debugPrint('[Capture] close/2: $e');
    }
    try {
      await camera.close(); // 3
    } catch (e) {
      debugPrint('[Capture] close/3: $e');
    }
    _timer?.cancel(); // 4
    if (!_evidenceHandedOff) await _deleteEvidence(); // 5
    return super.close(); // 6
  }
}
