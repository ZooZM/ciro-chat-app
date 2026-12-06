import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/drivers_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/stations_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/rejection_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Sessions extends Mock implements FuelSessionRepository {}

class _Cars extends Mock implements CarsRepository {}

class _Stations extends Mock implements StationsRepository {}

class _Drivers extends Mock implements DriversRepository {}

void main() {
  late _Sessions sessions;
  late _Cars cars;
  late _Stations stations;
  late _Drivers drivers;

  final at = DateTime.utc(2026, 5, 10, 8);
  final session = FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: SessionStatus.rejected,
    rejectionReasons: const [
      RejectionReason.unitPriceMismatch,
      RejectionReason.totalMismatch,
    ],
    createdAt: at,
    updatedAt: at,
  );
  final car = Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    updatedAt: at,
  );
  const station = Station(
    id: 'st1',
    name: 'Olaya',
    address: 'x',
    lat: 1,
    lng: 1,
    fuelTypes: {FuelType.gasoline95},
    isActive: true,
  );

  setUp(() {
    sessions = _Sessions();
    cars = _Cars();
    stations = _Stations();
    drivers = _Drivers();
    when(
      () => sessions.loadSession('v1'),
    ).thenAnswer((_) async => right(session));
    when(() => cars.watchCar('c1')).thenAnswer((_) => Stream.value(car));
    when(
      () => stations.getStation('st1'),
    ).thenAnswer((_) async => right(station));
    when(() => drivers.watchPeople()).thenAnswer(
      (_) => Stream.value({'d1': const Person(id: 'd1', name: 'Sara')}),
    );
  });

  RejectionDetailCubit cubit() =>
      RejectionDetailCubit(sessions, cars, stations, drivers);

  test('starts loading', () {
    expect(cubit().state.loading, isTrue);
  });

  test('shows the session with the car, driver and station names', () async {
    final c = cubit();
    await c.open('v1');
    expect(c.state.loading, isFalse);
    expect(c.state.session, session);
    expect(c.state.car, car);
    expect(c.state.driver?.name, 'Sara');
    expect(c.state.station?.name, 'Olaya');
    expect(c.state.error, isNull);
    await c.close();
  });

  test('reads the session without writing the cache', () async {
    final c = cubit();
    await c.open('v1');
    verifyNever(() => sessions.refreshSession(any()));
    verifyNever(() => sessions.releaseSession(any()));
    await c.close();
  });

  test(
    'a name that is not cached stays null, the reasons still show',
    () async {
      when(() => cars.watchCar('c1')).thenAnswer((_) => Stream.value(null));
      when(
        () => cars.refreshCar('c1'),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      when(
        () => stations.getStation('st1'),
      ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
      when(() => drivers.watchPeople()).thenAnswer((_) => Stream.value({}));
      final c = cubit();
      await c.open('v1');
      expect(c.state.session, session);
      expect(c.state.car, isNull);
      expect(c.state.station, isNull);
      expect(c.state.driver, isNull);
      await c.close();
    },
  );

  test('a car missing from the cache is fetched', () async {
    when(() => cars.watchCar('c1')).thenAnswer((_) => Stream.value(null));
    when(() => cars.refreshCar('c1')).thenAnswer((_) async => right(car));
    final c = cubit();
    await c.open('v1');
    expect(c.state.car, car);
    await c.close();
  });

  test('offline: the error, then Retry loads it', () async {
    when(
      () => sessions.loadSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = cubit();
    await c.open('v1');
    expect(c.state.session, isNull);
    expect(c.state.error, FuelErrorCode.offline);
    expect(c.state.loading, isFalse);

    when(
      () => sessions.loadSession('v1'),
    ).thenAnswer((_) async => right(session));
    await c.load();
    expect(c.state.session, session);
    expect(c.state.error, isNull);
    await c.close();
  });

  test('404 is "not found"', () async {
    when(
      () => sessions.loadSession('v1'),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.notFound)));
    final c = cubit();
    await c.open('v1');
    expect(c.state.notFound, isTrue);
    await c.close();
  });
}
