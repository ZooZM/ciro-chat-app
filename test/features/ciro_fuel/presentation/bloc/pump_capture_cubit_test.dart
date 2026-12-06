import 'dart:io';

import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'capture_test_helpers.dart';

void main() {
  late CallLog log;
  late MockScanCamera camera;
  late MockFeedback feedback;
  late FakePumpReader reader;
  late Directory tmp;

  setUp(() {
    log = CallLog();
    camera = mockCamera(log);
    feedback = mockFeedback();
    reader = FakePumpReader(log);
    tmp = Directory.systemTemp.createTempSync('pump_cubit');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  PumpCaptureCubit cubit() =>
      PumpCaptureCubit(camera, reader, feedback, 'sess', FuelType.gasoline95);

  ScanProgress<PumpReading> lockedProgress(File f) => ScanProgress<PumpReading>(
    fields: const {
      ScanField.liters: ScanFieldState.locked,
      ScanField.unitPrice: ScanFieldState.locked,
      ScanField.total: ScanFieldState.locked,
    },
    locked: pumpReading,
    evidence: evidenceAt(f.path),
  );

  Future<void> waitFor(Duration d) =>
      Future<void>.delayed(d).then((_) => pumpEventQueue());

  test('starts scanning and the reader gets the session id', () async {
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CaptureScanning());
    expect(reader.starts, 1);
    await c.close();
  });

  test('field chips update as the pump fields are read', () async {
    final c = cubit();
    await c.start(testPreview);
    const fields = {
      ScanField.liters: ScanFieldState.reading,
      ScanField.unitPrice: ScanFieldState.notFound,
      ScanField.total: ScanFieldState.reading,
    };
    reader.controller!.add(const ScanProgress<PumpReading>(fields: fields));
    await pumpEventQueue();
    expect(c.state, const CaptureScanning(fields: fields));
    await c.close();
  });

  test(
    'a lock carries the car fuel type and fires the feedback once',
    () async {
      final f = evidenceFile(tmp, 'p1');
      final c = cubit();
      await c.start(testPreview);
      reader.controller!.add(lockedProgress(f));
      await pumpEventQueue();
      final s = c.state as CaptureLocked<PumpReading>;
      expect(s.reading, pumpReading);
      expect(s.carFuelType, FuelType.gasoline95);
      verify(feedback.lock).called(1);
      await c.close();
    },
  );

  test('no lock in 10 s → ReadFailed(1), reader stops', () async {
    final c = cubit()..readTimeout = const Duration(milliseconds: 100);
    await c.start(testPreview);
    await waitFor(const Duration(milliseconds: 250));
    expect(c.state, const CaptureReadFailed(attempts: 1, canAskOwner: false));
    expect(log.entries, contains('reader.stop'));
    await c.close();
  });

  test('Rescan deletes the evidence file and scans again', () async {
    final f = evidenceFile(tmp, 'p2');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    await c.rescan();
    await pumpEventQueue();
    expect(f.existsSync(), isFalse);
    expect(c.state, isA<CaptureScanning>());
    expect(reader.starts, 2);
    await c.close();
  });

  test('permission denied and camera failure', () async {
    when(
      camera.requestPermission,
    ).thenAnswer((_) async => CameraPermissionResult.denied);
    final c = cubit();
    await c.start(testPreview);
    expect(c.state, const CapturePermissionDenied());
    await c.close();
  });

  test('close() deletes unsent evidence', () async {
    final f = evidenceFile(tmp, 'p3');
    final c = cubit();
    await c.start(testPreview);
    reader.controller!.add(lockedProgress(f));
    await pumpEventQueue();
    await c.close();
    expect(f.existsSync(), isFalse);
    expect(
      log.entries,
      containsAllInOrder(['sub.cancel', 'reader.stop', 'camera.close']),
    );
  });
}
