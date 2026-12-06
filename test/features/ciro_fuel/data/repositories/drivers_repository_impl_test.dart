import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/cars_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/drivers_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/driver_invitation.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import 'repo_test_harness.dart';

class _MockAuth extends Mock implements AuthLocalDataSource {}

void main() {
  late RepoHarness h;
  late DriversRepositoryImpl repo;
  late CarsRepositoryImpl cars;

  setUp(() async {
    h = await RepoHarness.create();
    final auth = _MockAuth();
    when(() => auth.getUserId()).thenAnswer((_) async => 'o1');
    cars = CarsRepositoryImpl(h.cars, h.local, auth);
    repo = DriversRepositoryImpl(h.drivers, h.local, auth, cars);
  });
  tearDown(() => h.dispose());

  FuelFailure failureOf(dynamic either) =>
      either.match((f) => f, (_) => throw StateError('expected a failure'))
          as FuelFailure;

  Map<String, dynamic> inv({
    String id = 'i1',
    String status = 'sent',
    Map<String, dynamic> extra = const {},
  }) => {
    'id': id,
    'ownerId': 'o1',
    'driverId': 'd1',
    'status': status,
    'car': {
      'id': 'c1',
      'brand': 'Toyota',
      'model': 'Camry',
      'licensePlate': 'ABC1234',
    },
    'createdAt': '2026-05-01T08:00:00.000Z',
    'updatedAt': '2026-05-01T08:00:00.000Z',
    ...extra,
  };

  void lists({List<Object?> received = const [], List<Object?> sent = const []}) {
    h.adapter
      ..on('GET /driver-invitations/received', Reply.ok(received))
      ..on('GET /driver-invitations/sent', Reply.ok(sent));
  }

  group('invite', () {
    test('a 409 FUEL_INVITE_EXISTS is inviteExists', () async {
      h.adapter.on(
        'POST /driver-invitations',
        Reply.error(409, 'exists', code: 'FUEL_INVITE_EXISTS'),
      );
      final r = await repo.invite(carId: 'c1', driverId: 'd1');
      expect(failureOf(r).code, FuelErrorCode.inviteExists);
    });

    test('a 403 is forbidden and a 404 is notFound', () async {
      h.adapter.on(
        'POST /driver-invitations',
        Reply.error(403, 'Only the car owner can invite drivers'),
      );
      expect(
        failureOf(await repo.invite(carId: 'c1', driverId: 'd1')).code,
        FuelErrorCode.forbidden,
      );
      h.adapter.on('POST /driver-invitations', Reply.error(404, 'Car not found'));
      expect(
        failureOf(await repo.invite(carId: 'c1', driverId: 'd1')).code,
        FuelErrorCode.notFound,
      );
    });

    test('offline writes nothing', () async {
      h.adapter.on('POST /driver-invitations', Reply.offline());
      final r = await repo.invite(carId: 'c1', driverId: 'd1');
      expect(failureOf(r).code, FuelErrorCode.offline);
      expect(await repo.watchSent().first, isEmpty);
    });

    test('success posts owner, driver and car, then caches the sent list', () async {
      h.adapter.on(
        'POST /driver-invitations',
        Reply.ok({
          'id': 'i1',
          'ownerId': 'o1',
          'driverId': 'd1',
          'carId': 'c1',
          'status': 'sent',
          'createdAt': '2026-05-01T08:00:00.000Z',
          'updatedAt': '2026-05-01T08:00:00.000Z',
        }, status: 201),
      );
      lists(
        sent: [
          inv(extra: {'driver': {'id': 'd1', 'name': 'Omar'}}),
        ],
      );
      final r = await repo.invite(carId: 'c1', driverId: 'd1');
      expect(r.isRight(), isTrue);
      final sent = await repo.watchSent().first;
      expect(sent.single.counterpart?.name, 'Omar');
      expect(sent.single.car?.brand, 'Toyota');
    });
  });

  group('accept and reject', () {
    test('accept refreshes the invitations and the cars I drive', () async {
      h.adapter
        ..on('PUT /driver-invitations/i1/accept', Reply.ok(null))
        ..on('GET /cars/driving', Reply.ok([
          {
            ...carJson(ownerId: 'o9'),
            'owner': {'id': 'o9', 'name': 'Layla'},
          },
        ]));
      lists(
        received: [
          inv(status: 'accepted', extra: {'owner': {'id': 'o9', 'name': 'Layla'}}),
        ],
      );
      final r = await repo.accept('i1');
      expect(r.isRight(), isTrue);
      expect((await repo.watchReceived().first).single.status, InvitationStatus.accepted);
      final driving = await cars.watchDrivingCars().first;
      expect(driving.single.relation, CarRelation.driver);
      expect(driving.single.owner?.name, 'Layla');
    });

    test('a 409 already accepted|rejected is inviteAnswered, and the list is refreshed', () async {
      h.adapter.on(
        'PUT /driver-invitations/i1/reject',
        Reply.error(409, 'Driver invitation already accepted'),
      );
      lists(received: [inv(status: 'accepted')]);
      final r = await repo.reject('i1');
      expect(failureOf(r).code, FuelErrorCode.inviteAnswered);
      expect((await repo.watchReceived().first).single.status, InvitationStatus.accepted);
    });

    test('offline answers nothing', () async {
      h.adapter.on('PUT /driver-invitations/i1/accept', Reply.offline());
      expect(failureOf(await repo.accept('i1')).code, FuelErrorCode.offline);
    });
  });

  group('lists and people', () {
    test('received and sent land in fuel_invitations, people in fuel_people', () async {
      lists(
        received: [
          inv(id: 'r1', extra: {'owner': {'id': 'o9', 'name': 'Layla', 'avatarUrl': '/l.png'}}),
        ],
        sent: [
          inv(id: 's1', extra: {'driver': {'id': 'd1', 'name': 'Omar'}}),
        ],
      );
      expect((await repo.refreshInvitations()).isRight(), isTrue);
      expect((await repo.watchReceived().first).single.id, 'r1');
      expect((await repo.watchSent().first).single.id, 's1');
      final people = await repo.watchPeople().first;
      expect(people['o9']?.name, 'Layla');
      expect(people['d1']?.name, 'Omar');
      expect(await h.local.lastSyncedAt(DriversRepositoryImpl.syncKey), isNotNull);
    });

    test('offline keeps the cached lists', () async {
      lists(received: [inv(id: 'r1')]);
      await repo.refreshInvitations();
      h.adapter.on('GET /driver-invitations/received', Reply.offline());
      expect(failureOf(await repo.refreshInvitations()).code, FuelErrorCode.offline);
      expect((await repo.watchReceived().first).single.id, 'r1');
    });

    test('the admin list GET /driver-invitations is never called', () async {
      lists();
      await repo.refreshInvitations();
      expect(h.adapter.calls, isNot(contains('GET /driver-invitations')));
    });
  });

  group('driving cars', () {
    test('are cached in fuel_cars with relation driver', () async {
      h.adapter.on('GET /cars/driving', Reply.ok([
        {
          ...carJson(ownerId: 'o9'),
          'owner': {'id': 'o9', 'name': 'Layla'},
        },
      ]));
      await cars.refreshDrivingCars();
      final rows = await h.local.read(FuelTable.cars);
      expect(rows.single['relation'], 'driver');
      expect((await cars.watchOwnedCars().first), isEmpty);
    });

    test('refreshing replaces only the driver rows', () async {
      await h.local.upsert(FuelTable.cars, [
        CarModel.toRow(
          CarModel.fromJson(carJson(ownerId: 'o1')),
        ),
      ]);
      h.adapter.on('GET /cars/driving', Reply.ok(<Object?>[]));
      await cars.refreshDrivingCars();
      expect((await cars.watchOwnedCars().first).single.id, 'c1');
    });
  });

  group('removeDriver', () {
    test('a 404 is notFound', () async {
      h.adapter.on(
        'DELETE /cars/c1/drivers/d1',
        Reply.error(404, 'Driver is not assigned to this car'),
      );
      expect(
        failureOf(await repo.removeDriver(carId: 'c1', driverId: 'd1')).code,
        FuelErrorCode.notFound,
      );
    });

    test('offline changes nothing', () async {
      h.adapter.on('DELETE /cars/c1/drivers/d1', Reply.offline());
      expect(
        failureOf(await repo.removeDriver(carId: 'c1', driverId: 'd1')).code,
        FuelErrorCode.offline,
      );
    });

    test('success takes the driver out of the cached car', () async {
      await h.local.upsert(FuelTable.cars, [
        CarModel.toRow(
          CarModel.fromJson({
            ...carJson(ownerId: 'o1'),
            'driverIds': ['d1', 'd2'],
          }),
        ),
      ]);
      h.adapter.on('DELETE /cars/c1/drivers/d1', Reply.ok(carJson(ownerId: 'o1')));
      final r = await repo.removeDriver(carId: 'c1', driverId: 'd1');
      expect(r.isRight(), isTrue);
      final Car car = (await cars.watchCar('c1').first)!;
      expect(car.driverIds, ['d2']);
    });
  });

  group('cancel and ownerDriverIds', () {
    test('cancel deletes the cached row', () async {
      lists(sent: [inv(id: 's1')]);
      await repo.refreshInvitations();
      h.adapter.on('DELETE /driver-invitations/s1', Reply.ok(inv(id: 's1')));
      expect((await repo.cancel('s1')).isRight(), isTrue);
      expect(await repo.watchSent().first, isEmpty);
    });

    test('404 "Owner drivers not found" is an empty list', () async {
      h.adapter.on(
        'GET /owner-drivers/owner/o1',
        Reply.error(404, 'Owner drivers not found'),
      );
      final r = await repo.ownerDriverIds();
      expect(r.getOrElse((_) => ['x']), isEmpty);
    });

    test('returns the driver ids', () async {
      h.adapter.on(
        'GET /owner-drivers/owner/o1',
        Reply.ok({'id': 'od', 'ownerId': 'o1', 'driverIds': ['d1']}),
      );
      expect((await repo.ownerDriverIds()).getOrElse((_) => []), ['d1']);
    });
  });
}
