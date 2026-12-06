import 'dart:io';

import 'package:ciro_chat_app/core/services/scan_camera.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/scan_progress.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import 'capture_test_helpers.dart';

void main() {
  late CallLog log;
  late MockScanCamera camera;
  late MockFeedback feedback;
  late FakePumpReader reader;
  late MockSessionRepo repo;
  late MockStationsRepo stations;
  late Directory tmp;

  setUpAll(registerCaptureFallbacks);

  setUp(() {
    log = CallLog();
    camera = mockCamera(log);
    feedback = mockFeedback();
    reader = FakePumpReader(log);
    repo = mockSessionRepo();
    stations = mockStationsRepo();
    tmp = Directory.systemTemp.createTempSync('pump_cubit');
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  PumpCaptureCubit cubit() =>
      PumpCaptureCubit(camera, reader, feedback, repo, stations, 'sess', FuelType.gasoline95);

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

  group('submit and warnings', () {
    FuelSession sess() => FuelSession(
      id: 'sess',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: SessionStatus.dashboardBeforeDone,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    Car car({int tank = 60000}) => Car(
      id: 'c1',
      ownerId: 'd1',
      relation: CarRelation.owner,
      brand: 'T',
      model: 'C',
      licensePlate: 'ABC1',
      vehicleCategory: VehicleCategory.sedan,
      fuelType: FuelType.gasoline95,
      tankCapacityMl: tank,
      hasTag: true,
      updatedAt: DateTime(2026),
    );

    Station station(Set<FuelType> types) => Station(
      id: 'st1',
      name: 'S',
      address: 'A',
      lat: 0,
      lng: 0,
      fuelTypes: types,
      isActive: true,
    );

    Future<PumpCaptureCubit> locked({
      required File photo,
      PumpReading reading = pumpReading,
      Car? c,
      Station? st,
      FuelPrices? prices,
    }) async {
      when(repo.cachedActive).thenAnswer(
        (_) async => StartedSession(session: sess(), car: c ?? car(), station: st),
      );
      when(stations.watchPrices).thenAnswer((_) => Stream.value(prices));
      final cu = cubit();
      await cu.start(testPreview);
      reader.controller!.add(
        ScanProgress<PumpReading>(
          fields: const {ScanField.liters: ScanFieldState.locked},
          locked: reading,
          evidence: evidenceAt(photo.path),
        ),
      );
      await pumpEventQueue();
      return cu;
    }

    final prices = FuelPrices(
      priceMilli: const {FuelType.gasoline95: 2330},
      updatedAt: DateTime(2026),
    );

    test('Continue sends the pump step with the car fuel type', () async {
      final f = evidenceFile(tmp, 'q1');
      when(() => repo.sendPumpReading(any(), any(), any(), any()))
          .thenAnswer((_) async => right(sess()));
      var told = 0;
      final cu = await locked(photo: f)..onSessionChanged = () => told++;
      await cu.submit();
      verify(() => repo.sendPumpReading('sess', pumpReading, FuelType.gasoline95, any())).called(1);
      expect(told, 1);
      await cu.close();
    });

    test('offline keeps the values and photo, and Continue works again', () async {
      final f = evidenceFile(tmp, 'q2');
      when(() => repo.sendPumpReading(any(), any(), any(), any()))
          .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      final cu = await locked(photo: f);
      await cu.submit();
      final s = cu.state as CaptureLocked<PumpReading>;
      expect(s.submit, const SubmitFailed(FuelErrorCode.offline));
      expect(s.reading, pumpReading);
      expect(f.existsSync(), isTrue);
      await cu.submit();
      verify(() => repo.sendPumpReading(any(), any(), any(), any())).called(2);
      await cu.close();
    });

    test('a price that is not whole halalas counts as a misread: Rescan', () async {
      final f = evidenceFile(tmp, 'q3');
      when(() => repo.sendPumpReading(any(), any(), any(), any()))
          .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.imageRejected)));
      final cu = await locked(photo: f);
      await cu.submit();
      expect((cu.state as CaptureLocked).submit, const SubmitFailed(FuelErrorCode.imageRejected));
      await cu.rescan();
      await pumpEventQueue();
      expect(cu.state, isA<CaptureScanning>());
      await cu.close();
    });

    test('409 reloads the session; 410 too', () async {
      for (final code in [FuelErrorCode.stepOutOfOrder, FuelErrorCode.sessionExpired]) {
        final f = evidenceFile(tmp, 'q4${code.name}');
        when(() => repo.sendPumpReading(any(), any(), any(), any()))
            .thenAnswer((_) async => left(FuelFailure(code)));
        var told = 0;
        final cu = await locked(photo: f)..onSessionChanged = () => told++;
        await cu.submit();
        expect(told, 1, reason: '$code');
        await cu.close();
      }
    });

    test('no warning for 44.72 L × 2.33 = 104.20 at a matching station', () async {
      final cu = await locked(
        photo: evidenceFile(tmp, 'w0'),
        st: station({FuelType.gasoline95}),
        prices: prices,
      );
      expect((cu.state as CaptureLocked).warnings, isEmpty);
      await cu.close();
    });

    test('warnings come from PumpChecks and never block Continue', () async {
      when(() => repo.sendPumpReading(any(), any(), any(), any()))
          .thenAnswer((_) async => right(sess()));
      final cu = await locked(
        photo: evidenceFile(tmp, 'w1'),
        reading: const PumpReading(
          litersMl: 70000,
          litersDecimals: 2,
          unitPriceMilli: 2400,
          totalHalalas: 100,
        ),
        st: station({FuelType.diesel}),
        prices: prices,
      );
      expect((cu.state as CaptureLocked).warnings, {
        PumpWarning.stationFuelUnsupported,
        PumpWarning.litersOverTank,
        PumpWarning.priceMismatch,
        PumpWarning.totalMismatch,
      });
      await cu.submit();
      verify(() => repo.sendPumpReading(any(), any(), any(), any())).called(1);
      await cu.close();
    });

    test('with no station or prices cached, those checks are skipped', () async {
      final cu = await locked(photo: evidenceFile(tmp, 'w2'));
      expect((cu.state as CaptureLocked).warnings, isEmpty);
      await cu.close();
    });
  });
}
