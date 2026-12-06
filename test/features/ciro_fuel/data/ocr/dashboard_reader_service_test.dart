import 'dart:async';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_reader_service.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/meter_scan_pipeline.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:flutter_test/flutter_test.dart';

import 'reader_test_harness.dart';

OcrSnapshot odo([int km = 152340, int? dte = 80]) => OcrSnapshot([
      inside('ODO $km km', 0),
      if (dte != null) inside('DTE $dte km', 1),
    ]);

void main() {
  late Directory tmp;
  late FakeScanCamera camera;
  late FakeEvidence evidence;
  late TestClock clock;
  late FakeQr qr;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('dash_reader');
    camera = FakeScanCamera();
    evidence = FakeEvidence(tmp);
    clock = TestClock();
    qr = FakeQr('ciro-fuel:car:ABC123');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  DashboardReaderService reader(FakeOcrEngine engine) =>
      DashboardReaderService(camera, FakeEngines(engine), qr)
        ..evidenceWriter = evidence.write
        ..gate = clock.gate()
        ..preRotateCrops = false;

  /// Starts a scan and returns the events collected so far.
  ({
    List<ScanProgress<DashboardReading>> events,
    List<Object> errors,
    Future<void> done,
  }) run(DashboardReaderService r, {bool readQr = true}) {
    final events = <ScanProgress<DashboardReading>>[];
    final errors = <Object>[];
    final done = Completer<void>();
    r
        .start(
          GuideBox.dashboard,
          previewSize: previewSize,
          readQr: readQr,
          sessionId: 'sess',
          step: 'dashboard-before',
        )
        .listen(
          events.add,
          onError: errors.add,
          onDone: done.complete,
        );
    return (events: events, errors: errors, done: done.future);
  }

  Future<void> feed(int n, {int from = 1}) async {
    for (var i = 0; i < n; i++) {
      clock.tick();
      camera.push(nv21Frame(from + i));
      await settle();
    }
  }

  test('frames are dropped while busy', () async {
    final engine = FakeOcrEngine([odo()])..block = Completer<void>();
    final r = reader(engine);
    run(r);
    await settle();
    for (var i = 1; i <= 4; i++) {
      clock.tick();
      camera.push(nv21Frame(i));
      await settle();
    }
    expect(engine.calls, 1, reason: 'one in flight; the rest were dropped');
    engine.block!.complete();
    await settle();
    // Nothing queued: after release, no frame is waiting.
    expect(engine.calls, 1);
  });

  test('only changed field states are emitted', () async {
    final engine = FakeOcrEngine([odo(), odo(), odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    // reading → (same, not emitted) → locked
    expect(out.events.length, 2);
    expect(out.events.first.fields[ScanField.odometer], ScanFieldState.reading);
    expect(out.events.last.fields[ScanField.odometer], ScanFieldState.locked);
    expect(out.events.last.locked, isNotNull);
  });

  test('lines outside the crop are dropped', () async {
    final engine = FakeOcrEngine([
      OcrSnapshot([outside('ODO 152340 km')]),
    ]);
    final out = run(reader(engine));
    await settle();
    await feed(5);
    expect(out.events.every((e) => e.locked == null), isTrue);
    expect(out.events.length, 1);
    expect(out.events.single.fields[ScanField.odometer], ScanFieldState.notFound);
  });

  test('on lock the frame stream is cancelled and the third frame is encoded',
      () async {
    final engine = FakeOcrEngine([odo(), odo(), odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    // A frame arriving after the lock must not become the evidence.
    clock.tick();
    camera.push(nv21Frame(4));
    await settle();
    expect(camera.cancels, 1);
    expect(evidence.markers, [3], reason: 'the third equal frame, not the latest');
    expect(evidence.rotations, [90]);
    await out.done;
    expect(engine.closed, isTrue);
    final locked = out.events.last;
    expect(locked.locked?.odometerKm, 152340);
    expect(locked.locked?.dteKm, 80);
    expect(locked.evidence?.filePath, evidence.files.single.path);
    expect(locked.evidence?.ocrRaw, 'ODO 152340 km\nDTE 80 km');
    expect(locked.locked?.ocrRaw, 'ODO 152340 km\nDTE 80 km');
  });

  test('ocrRaw is capped at 4,000 characters', () async {
    final long = OcrSnapshot([
      inside('ODO 152340 km', 0),
      inside('x' * 5000, 1),
    ]);
    final engine = FakeOcrEngine([long]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    expect(out.events.last.evidence!.ocrRaw.length, 4000);
  });

  test('readQr adds qrValue from the evidence JPEG', () async {
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    expect(out.events.last.locked?.qrValue, 'ciro-fuel:car:ABC123');
    expect(qr.paths, [evidence.files.single.path]);
  });

  test('without readQr the QR reader is not called', () async {
    final engine = FakeOcrEngine([odo()]);
    final out = run(reader(engine), readQr: false);
    await settle();
    await feed(3);
    expect(out.events.last.locked?.qrValue, isNull);
    expect(qr.paths, isEmpty);
  });

  test('one ML Kit error skips that frame', () async {
    final engine = FakeOcrEngine([
      Exception('boom'),
      odo(),
      odo(),
      odo(),
    ]);
    final out = run(reader(engine));
    await settle();
    await feed(4);
    expect(out.events.last.locked, isNotNull);
    expect(out.errors, isEmpty);
  });

  test('three errors in a row end the stream with OcrUnavailable', () async {
    final engine = FakeOcrEngine([Exception('boom')]);
    final out = run(reader(engine));
    await settle();
    await feed(3);
    await out.done;
    expect(out.errors.single, isA<OcrUnavailable>());
    expect(engine.closed, isTrue);
  });

  test('an error between good frames resets the error count', () async {
    final engine = FakeOcrEngine([
      Exception('a'),
      Exception('b'),
      odo(),
      Exception('c'),
      Exception('d'),
      odo(),
    ]);
    final out = run(reader(engine));
    await settle();
    await feed(6);
    expect(out.errors, isEmpty);
  });

  test('stop() closes the engine and deletes no files', () async {
    final engine = FakeOcrEngine([odo()]);
    final r = reader(engine);
    final out = run(r);
    await settle();
    await feed(3);
    final file = evidence.files.single;
    await r.stop();
    expect(engine.closed, isTrue);
    expect(file.existsSync(), isTrue);
    await out.done;
  });

  test('stop() mid-scan cancels the camera stream', () async {
    final engine = FakeOcrEngine([odo()]);
    final r = reader(engine);
    run(r);
    await settle();
    await feed(1);
    await r.stop();
    expect(camera.cancels, 1);
    expect(engine.closed, isTrue);
  });
}
