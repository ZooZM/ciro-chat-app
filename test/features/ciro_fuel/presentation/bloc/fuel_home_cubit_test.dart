import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import '../fake_drivers_repository.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements FuelSessionRepository {}

class _Cars extends Mock implements CarsRepository {}

void main() {
  late _Repo repo;
  late _Cars cars;
  late FakeDriversRepository drivers;
  late StreamController<List<Car>> drivingStream;
  late StreamController<List<Car>> carStream;
  final updated = DateTime.utc(2026, 5, 1, 8);

  StartedSession started(SessionStatus s) => StartedSession(
    session: FuelSession(
      id: 'v1',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: s,
      createdAt: updated,
      updatedAt: updated,
    ),
  );

  FuelHomeCubit cubit({Duration since = const Duration(minutes: 5)}) =>
      FuelHomeCubit(repo, cars, drivers)..now = () => updated.add(since);

  setUp(() {
    repo = _Repo();
    cars = _Cars();
    drivers = FakeDriversRepository();
    drivingStream = StreamController<List<Car>>.broadcast();
    carStream = StreamController<List<Car>>.broadcast();
    when(() => cars.watchDrivingCars()).thenAnswer((_) => drivingStream.stream);
    when(() => cars.refreshDrivingCars()).thenAnswer((_) async => right(<Car>[]));
    when(() => repo.restoreActive()).thenAnswer((_) async => right(null));
    when(() => repo.cachedActive()).thenAnswer((_) async => null);
    when(() => cars.watchOwnedCars()).thenAnswer((_) => carStream.stream);
    when(() => cars.refreshOwnedCars()).thenAnswer((_) async => right(<Car>[]));
    when(() => cars.lastSyncedAt()).thenAnswer((_) async => null);
  });

  tearDown(() async {
    await carStream.close();
    await drivingStream.close();
    await drivers.close();
  });

  Car aCar(String id) => Car(
    id: id,
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    updatedAt: updated,
  );

  group('owner cars', () {
    test('the cars come from the cache stream, and an empty list is "no cars"', () async {
      final c = cubit();
      await c.load();
      carStream.add([]);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.carsLoaded, isTrue);
      expect(c.state.cars, isEmpty);
      carStream.add([aCar('c1'), aCar('c2')]);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.cars.map((x) => x.id), ['c1', 'c2']);
      await c.close();
    });

    test('a refresh only asks the repository; the screen follows the stream', () async {
      final c = cubit();
      await c.load();
      verify(() => cars.refreshOwnedCars()).called(1);
      expect(c.state.cars, isEmpty, reason: 'a refresh result is not used directly');
      await c.close();
    });

    test('offline keeps the cache and shows last updated', () async {
      final synced = DateTime.utc(2026, 5, 1, 7);
      when(() => cars.refreshOwnedCars())
          .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      when(() => cars.lastSyncedAt()).thenAnswer((_) async => synced);
      final c = cubit();
      await c.load();
      carStream.add([aCar('c1')]);
      await Future<void>.delayed(Duration.zero);
      await c.refreshCars();
      expect(c.state.offline, isTrue);
      expect(c.state.carsSyncedAt, synced);
      expect(c.state.cars, hasLength(1));
      await c.close();
    });

    test('an error shows Retry, and Retry clears it', () async {
      when(() => cars.refreshOwnedCars())
          .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.unknown)));
      final c = cubit();
      await c.load();
      await c.refreshCars();
      expect(c.state.carsError, FuelErrorCode.unknown);
      expect(c.state.offline, isFalse);

      when(() => cars.refreshOwnedCars()).thenAnswer((_) async => right(<Car>[]));
      await c.refreshCars();
      expect(c.state.carsError, isNull);
      await c.close();
    });

    test('closing stops listening to the cache', () async {
      final c = cubit();
      await c.load();
      await c.close();
      expect(carStream.hasListener, isFalse);
    });
  });

  test('no session → no banner, loading ends', () async {
    when(() => repo.cachedActive()).thenAnswer((_) async => null);
    final c = cubit();
    await c.load();
    expect(c.state.active, isNull);
    expect(c.state.loading, isFalse);
  });

  test('an open session shows the banner from the cache at once', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit();
    final seen = <FuelHomeState>[];
    c.stream.listen(seen.add);
    await c.load();
    expect(c.state.active?.session.id, 'v1');
    expect(seen.first.active, isNotNull, reason: 'before the server answers');
    expect(seen.first.loading, isTrue);
  });

  test('a session found on the server (B-13) shows the banner', () async {
    var calls = 0;
    when(() => repo.cachedActive()).thenAnswer(
      (_) async => ++calls == 1 ? null : started(SessionStatus.tagScanned),
    );
    final c = cubit();
    await c.load();
    verify(() => repo.restoreActive()).called(1);
    expect(c.state.active, isNotNull);
  });

  for (final s in [
    SessionStatus.accepted,
    SessionStatus.rejected,
    SessionStatus.expired,
    SessionStatus.canceled,
  ]) {
    test('a final session ($s) hides the banner', () async {
      when(() => repo.cachedActive()).thenAnswer((_) async => started(s));
      final c = cubit();
      await c.load();
      expect(c.state.active, isNull);
    });
  }

  test('an open session past 30 minutes hides the banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit(since: const Duration(minutes: 31));
    await c.load();
    expect(c.state.active, isNull);
  });

  test('offline restore keeps the cached banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    when(
      () => repo.restoreActive(),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = cubit();
    await c.load();
    expect(c.state.active, isNotNull);
    expect(c.state.loading, isFalse);
  });

  group('driver side', () {
    test('cars I drive, and pending invitations, follow their caches', () async {
      final c = cubit();
      await c.load();
      drivingStream.add([
        Car(
          id: 'x1',
          ownerId: 'o9',
          relation: CarRelation.driver,
          brand: 'Kia',
          model: 'Rio',
          licensePlate: 'JKL1111',
          vehicleCategory: VehicleCategory.sedan,
          updatedAt: updated,
        ),
      ]);
      drivers.received.add([
        invitation(),
        invitation(id: 'i2', status: InvitationStatus.accepted),
      ]);
      drivers.sent.add([invitation(id: 's1', direction: InvitationDirection.sent)]);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.drivingCars.single.id, 'x1');
      expect(c.state.pendingInvitations, 1);
      expect(c.state.sentPending, 1);
      await c.close();
    });

    test('the drivers row counts distinct drivers across my cars', () async {
      final c = cubit();
      await c.load();
      carStream.add([
        aCar('c1').copyWith(driverIds: ['d1', 'd2']),
        aCar('c2').copyWith(driverIds: ['d2']),
      ]);
      await Future<void>.delayed(Duration.zero);
      expect(c.state.driversCount, 2);
      await c.close();
    });

    test('a refresh also asks for the cars I drive and my invitations', () async {
      final c = cubit();
      await c.load();
      verify(() => cars.refreshDrivingCars()).called(1);
      expect(drivers.calls, contains('refresh'));
      await c.close();
    });
  });
}
