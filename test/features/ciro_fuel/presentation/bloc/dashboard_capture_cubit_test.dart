import 'dart:io';

import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'capture_test_helpers.dart';

void main() {
  late CallLog log;
  late MockScanCamera camera;
  late MockFeedback feedback;
  late FakeDashboardReader reader;
  late Directory tmp;

  setUp(() {
    log = CallLog();
    camera = mockCamera(log);
    feedback = mockFeedback();
    reader = FakeDashboardReader(log);
    tmp = Directory.systemTemp.createTempSync('dash_cubit');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  DashboardCaptureCubit cubit({
    DashboardCaptureMode mode = DashboardCaptureMode.before,
  }) => DashboardCaptureCubit(camera, reader, feedback, mode, 'sess');

  ScanProgress<DashboardReading> lockedProgress(File f) =>
      ScanProgress<DashboardReading>(
        fields: const {ScanField.odometer: ScanFieldState.locked},
        locked: dashboardReading,
        evidence: evidenceAt(f.path),
      );

  test('Initializing → Scanning and the reader starts', () async {
    final c = cubit();
    final states = <CaptureState>[];
    c.stream.listen(states.add);
    await c.start(testPreview);
    await pumpEventQueue();
    expect(states.first, const CaptureInitializing());
    expect(states.last, const CaptureScanning());
    expect(reader.starts, 1);
    verify(camera.open).called(1);
    await c.close();
  });

  test('mode before passes readQr: true, mode after false', () async {
    final before = cubit();
    await before.start(testPreview);
    expect(reader.lastReadQr, isTrue);
    expect(reader.lastStep, 'dashboard-before');
    await before.close();
    final after = cubit(mode: DashboardCaptureMode.after);
    await after.start(testPreview);
    expect(reader.lastReadQr, isFalse);
    expect(reader.lastStep, 'dashboard-after');
    await after.close();
  });

  test('permission denied', () async {
    when(
      camera.requestPermission,
    ).thenAnswer((_) async => CameraPermissionResult.denied);
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied());
    verifyNever(camera.open);
    await c.close();
  });

  test('permission permanently denied', () async {
    when(
      camera.requestPermission,
    ).thenAnswer((_) async => CameraPermissionResult.permanentlyDenied);
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied(permanently: true));
    await c.close();
  });

  test('CameraAccessDenied from open() shows the permission view', () async {
    when(camera.open).thenThrow(const CameraAccessDenied(permanently: true));
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied(permanently: true));
    await c.close();
  });

  test('a camera failure is cameraUnavailable', () async {
    when(camera.open).thenThrow(const ScanCameraUnavailable('no camera'));
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CaptureError(FuelErrorCode.cameraUnavailable));
    await c.close();
  });

  test('ScanProgress updates the field chips', () async {
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(
      const ScanProgress<DashboardReading>(fields: scanning),
    );
    await pumpEventQueue();
    expect(c.state, const CaptureScanning(fields: scanning));
    await c.close();
  });

  test(
    'a lock → Locked, feedback.lock() exactly once, camera released',
    () async {
      final f = evidenceFile(tmp, 'a');
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(lockedProgress(f));
      reader.controller!.add(lockedProgress(f)); // a duplicate must not re-fire
      await pumpEventQueue();
      final s = c.state as CaptureLocked<DashboardReading>;
      expect(s.reading, dashboardReading);
      expect(s.evidence.filePath, f.path);
      verify(feedback.lock).called(1);
      verify(camera.close).called(greaterThanOrEqualTo(1));
      await c.close();
    },
  );

  Future<void> waitFor(Duration d) =>
      Future<void>.delayed(d).then((_) => pumpEventQueue());

  test('the read timer is 10 s by default', () {
    expect(cubit().readTimeout, const Duration(seconds: 10));
  });

  test('no lock in time → ReadFailed(1) and the reader stops', () async {
    final c = cubit()..readTimeout = const Duration(milliseconds: 200);
    await c.start(testPreview);
    await waitFor(const Duration(milliseconds: 80));
    expect(c.state, isA<CaptureScanning>(), reason: 'not before the timeout');
    await waitFor(const Duration(milliseconds: 300));
    expect(c.state, const CaptureReadFailed(attempts: 1, canAskOwner: false));
    expect(log.entries, contains('reader.stop'));
    await c.close();
  });

  test('after 3 attempts: ReadFailed(3) and canAskOwner is false while the '
      'capability is off', () async {
    final c = cubit()..readTimeout = const Duration(milliseconds: 40);
    await c.start(testPreview);
    for (var i = 1; i <= 3; i++) {
      await waitFor(const Duration(milliseconds: 150));
      expect(c.state, isA<CaptureReadFailed>(), reason: 'attempt $i');
      if (i < 3) {
        await c.rescan();
        await pumpEventQueue();
        expect(c.state, isA<CaptureScanning>());
      }
    }
    expect(c.state, const CaptureReadFailed(attempts: 3, canAskOwner: false));
    await c.close();
  });

  test(
    'canAskOwner turns on at 3 attempts once the capability is on',
    () async {
      final c = cubit()
        ..readTimeout = const Duration(milliseconds: 40)
        ..ownerRequestsEnabled = true;
      await c.start(testPreview);
      for (var i = 1; i <= 3; i++) {
        await waitFor(const Duration(milliseconds: 150));
        if (i < 3) {
          expect((c.state as CaptureReadFailed).canAskOwner, isFalse);
          await c.rescan();
          await pumpEventQueue();
        }
      }
      expect(c.state, const CaptureReadFailed(attempts: 3, canAskOwner: true));
      await c.close();
    },
  );

  test(
    'Rescan from Locked deletes the evidence file and scans again',
    () async {
      final f = evidenceFile(tmp, 'b');
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(lockedProgress(f));
      await pumpEventQueue();
      expect(f.existsSync(), isTrue);
      await c.rescan();
      await pumpEventQueue();
      expect(f.existsSync(), isFalse);
      expect(c.state, isA<CaptureScanning>());
      expect(reader.starts, 2);
      await c.close();
    },
  );

  test('toggleTorch switches the torch while scanning', () async {
    final c = cubit();
    await c.start(testPreview);
    await c.toggleTorch();
    expect(c.state, const CaptureScanning(torchOn: true));
    verify(() => camera.setTorch(true)).called(1);
    await c.toggleTorch();
    expect(c.state, const CaptureScanning());
    verify(() => camera.setTorch(false)).called(1);
    await c.close();
  });

  test(
    'the app going inactive closes the camera; resuming reopens it',
    () async {
      final c = cubit();
      await c.start(testPreview);
      log.entries.clear();
      await c.onAppInactive();
      expect(
        log.entries,
        containsAllInOrder(['sub.cancel', 'reader.stop', 'camera.close']),
      );
      log.entries.clear();
      await c.onAppResumed();
      await pumpEventQueue();
      expect(log.entries, contains('camera.open'));
      expect(c.state, isA<CaptureScanning>());
      expect(reader.starts, 2);
      await c.close();
    },
  );

  test('a locked step is not restarted when the app resumes', () async {
    final f = evidenceFile(tmp, 'c');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    await c.onAppInactive();
    await c.onAppResumed();
    expect(c.state, isA<CaptureLocked<DashboardReading>>());
    expect(reader.starts, 1);
    await c.close();
  });

  test('a reader error is ocrUnavailable', () async {
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.addError(StateError('three in a row'));
    await pumpEventQueue();
    expect(c.state, const CaptureError(FuelErrorCode.ocrUnavailable));
    await c.close();
  });

  test('close() runs the steps in order and deletes unsent evidence', () async {
    final f = evidenceFile(tmp, 'd');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    log.entries.clear();
    await c.close();
    expect(
      log.entries,
      containsAllInOrder(['sub.cancel', 'reader.stop', 'camera.close']),
    );
    expect(f.existsSync(), isFalse);
  });

  test('pickGauge works on the after step only', () async {
    final f = evidenceFile(tmp, 'e');
    final after = cubit(mode: DashboardCaptureMode.after);
    await after.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    after.pickGauge(GaugePosition.half);
    expect(
      (after.state as CaptureLocked<DashboardReading>).gauge,
      GaugePosition.half,
    );
    await after.close();

    final before = cubit();
    await before.start(testPreview);
    reader.controller!.add(lockedProgress(evidenceFile(tmp, 'f')));
    await pumpEventQueue();
    before.pickGauge(GaugePosition.half);
    expect((before.state as CaptureLocked<DashboardReading>).gauge, isNull);
    await before.close();
  });
}
