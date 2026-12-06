import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/cars_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'repo_test_harness.dart';

class _MockAuth extends Mock implements AuthLocalDataSource {}

void main() {
  late RepoHarness h;
  late CarsRepositoryImpl repo;
  late _MockAuth auth;

  setUp(() async {
    h = await RepoHarness.create();
    auth = _MockAuth();
    when(() => auth.getUserId()).thenAnswer((_) async => 'o1');
    repo = CarsRepositoryImpl(h.cars, h.local, auth);
  });
  tearDown(() => h.dispose());

  FuelFailure failureOf(dynamic either) =>
      either.match((f) => f, (_) => throw StateError('expected a failure'))
          as FuelFailure;

  Car carOf(dynamic either) =>
      either.match((f) => throw StateError('failed: ${f.code}'), (c) => c)
          as Car;

  Map<String, dynamic> car({
    String id = 'c1',
    Object? category,
    String plate = 'ABD1234',
  }) => {
    ...carJson(ownerId: 'o1'),
    'id': id,
    'licensePlate': plate,
    if (category != null) 'ownershipCategory': category,
  };

  CarDraft draft({String? photo = '/tmp/car.jpg', String? url}) => CarDraft(
    brand: 'Toyota',
    model: 'Camry',
    plateInput: 'abd 1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityInput: '60',
    lifetimeKmInput: '1000',
    localPhotoPath: photo == null ? null : h.evidenceFile('draft').path,
    uploadedPhotoUrl: url,
    ownershipCategory: OwnershipCategory.family,
  );

  test('owner cars flow network → fuel_cars → stream', () async {
    h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'private')]));
    final seen = <int>[];
    final sub = repo.watchOwnedCars().listen((l) => seen.add(l.length));
    await until(() => seen.isNotEmpty);
    expect(seen.last, 0);
    await repo.refreshOwnedCars();
    await until(() => seen.last == 1);
    expect(seen.last, 1);
    expect(await repo.lastSyncedAt(), isNotNull);
    await sub.cancel();
  });

  test('offline serves the cache with lastSyncedAt', () async {
    h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'private')]));
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/owner/o1', Reply.offline());
    final result = await repo.refreshOwnedCars();
    expect(failureOf(result).code, FuelErrorCode.offline);
    final cached = await repo.watchOwnedCars().first;
    expect(cached.single.id, 'c1');
    expect(await repo.lastSyncedAt(), isNotNull);
  });

  test('a refresh removes cars the server no longer has', () async {
    h.adapter.on(
      'GET /cars/owner/o1',
      Reply.ok([car(category: 'private'), car(id: 'c2', plate: 'ABD5555', category: 'private')]),
    );
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'private')]));
    await repo.refreshOwnedCars();
    expect((await repo.watchOwnedCars().first).map((c) => c.id), ['c1']);
  });

  group('category (R24)', () {
    test('comes from car-ownerships while the car has none', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([car()]));
      h.adapter.on(
        'GET /car-ownerships/owner/o1',
        Reply.ok([
          {
            'id': 'r1', 'ownerId': 'o1', 'carId': 'c1', 'category': 'private',
            'updatedAt': '2026-05-01T08:00:00.000Z',
          },
          {
            'id': 'r2', 'ownerId': 'o1', 'carId': 'c1', 'category': 'business',
            'updatedAt': '2026-05-02T08:00:00.000Z',
          },
        ]),
      );
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipCategory, OwnershipCategory.business);
      expect(cars.single.ownershipRecordId, 'r2');
    });

    test('comes from the car once it carries one', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'family')]));
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipCategory, OwnershipCategory.family);
      expect(h.adapter.calls, isNot(contains('GET /car-ownerships/owner/o1')));
    });

    test('a failing car-ownerships list does not fail the cars', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([car()]));
      h.adapter.on('GET /car-ownerships/owner/o1', Reply.error(500, 'boom'));
      final cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      expect(cars.single.ownershipCategory, isNull);
    });

    test('changing it updates the car, or the record on an old server', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'private')]));
      var cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      h.adapter.on('PUT /cars/c1', Reply.ok(car(category: 'business')));
      final changed = carOf(
        await repo.changeCategory(cars.single, OwnershipCategory.business),
      );
      expect(changed.ownershipCategory, OwnershipCategory.business);

      h.adapter.on('GET /cars/owner/o1', Reply.ok([car()]));
      h.adapter.on(
        'GET /car-ownerships/owner/o1',
        Reply.ok([
          {
            'id': 'r1', 'ownerId': 'o1', 'carId': 'c1', 'category': 'private',
            'updatedAt': '2026-05-01T08:00:00.000Z',
          },
        ]),
      );
      cars = (await repo.refreshOwnedCars()).getOrElse((_) => []);
      h.adapter.on(
        'PATCH /car-ownerships/r1',
        Reply.ok({'id': 'r1', 'category': 'family'}),
      );
      final legacy = carOf(
        await repo.changeCategory(cars.single, OwnershipCategory.family),
      );
      expect(legacy.ownershipCategory, OwnershipCategory.family);
      expect(h.adapter.calls, contains('PATCH /car-ownerships/r1'));
    });
  });

  group('writes', () {
    test('create uploads the photo, posts the car and caches it', () async {
      h.adapter.on('POST /chat/upload', Reply.ok({'fileUrl': '/uploads/a.jpg'}));
      h.adapter.on(
        'POST /cars',
        Reply.ok({...car(category: 'family'), 'image': '/uploads/a.jpg'}),
        );
      final created = carOf(await repo.addCar(draft()));
      expect(created.id, 'c1');
      expect(h.adapter.calls, ['POST /chat/upload', 'POST /cars']);
      expect((await repo.watchOwnedCars().first).single.id, 'c1');
    });

    test('the create body carries the owner, the plate fixed and liters', () async {
      Object? sent;
      h.adapter.routes['POST /chat/upload'] = (_) => Reply.ok({'fileUrl': '/uploads/a.jpg'});
      h.adapter.routes['POST /cars'] = (o) {
        sent = o.data;
        return Reply.ok(car(category: 'family'));
      };
      await repo.addCar(draft());
      expect(sent, {
        'brand': 'Toyota',
        'model': 'Camry',
        'licensePlate': 'ABD1234',
        'vehicleCategory': 'sedan',
        'fuelType': 'gasoline_95',
        'lifeTimeKilometers': 1000,
        'tankCapacity': 60.0,
        'image': '/uploads/a.jpg',
        'owner': 'o1',
        'ownershipCategory': 'family',
      });
    });

    test('update never sends the owner and keeps the photo when none is picked', () async {
      Map<String, dynamic>? sent;
      h.adapter.routes['PUT /cars/c1'] = (o) {
        sent = Map<String, dynamic>.from(o.data as Map);
        return Reply.ok(car(category: 'family'));
      };
      final result = await repo.updateCar(
        'c1',
        draft(photo: null, url: '/uploads/keep.jpg'),
      );
      expect(result.isRight(), isTrue);
      expect(sent!.containsKey('owner'), isFalse);
      expect(sent!['image'], '/uploads/keep.jpg');
      expect(h.adapter.calls, ['PUT /cars/c1']);
    });

    test('a draft with no photo at all is invalid input, nothing is sent', () async {
      final result = await repo.addCar(draft(photo: null));
      expect(failureOf(result).code, FuelErrorCode.invalidInput);
      expect(h.adapter.calls, isEmpty);
    });

    test('delete removes the cached car', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'private')]));
      await repo.refreshOwnedCars();
      h.adapter.on('DELETE /cars/c1', Reply.ok(car(category: 'private')));
      expect((await repo.deleteCar('c1')).isRight(), isTrue);
      expect(await repo.watchOwnedCars().first, isEmpty);
    });

    test('every write is offline when the phone is', () async {
      h.adapter.on('POST /chat/upload', Reply.offline());
      h.adapter.on('POST /cars', Reply.offline());
      h.adapter.on('PUT /cars/c1', Reply.offline());
      h.adapter.on('DELETE /cars/c1', Reply.offline());
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.offline);
      expect(
        failureOf(await repo.updateCar('c1', draft(photo: null, url: '/u.jpg'))).code,
        FuelErrorCode.offline,
      );
      expect(failureOf(await repo.deleteCar('c1')).code, FuelErrorCode.offline);
    });
  });

  group('errors', () {
    setUp(() {
      h.adapter.on('POST /chat/upload', Reply.ok({'fileUrl': '/u.jpg'}));
    });

    test('403 → forbidden', () async {
      h.adapter.on('POST /cars', Reply.error(403, 'Not allowed for this user'));
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.forbidden);
    });

    test('404 → notFound', () async {
      h.adapter.on('PUT /cars/c1', Reply.error(404, 'Car not found'));
      expect(
        failureOf(await repo.updateCar('c1', draft(photo: null, url: '/u.jpg'))).code,
        FuelErrorCode.notFound,
      );
    });

    test('409 FUEL_PLATE_TAKEN → plateTaken', () async {
      h.adapter.on(
        'POST /cars',
        Reply.error(409, 'A car with this plate already exists', code: 'FUEL_PLATE_TAKEN'),
      );
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.plateTaken);
    });

    test('409 FUEL_CAR_SESSION_ACTIVE on delete → carBusy', () async {
      h.adapter.on(
        'DELETE /cars/c1',
        Reply.error(409, 'The car has a fueling session in progress',
            code: 'FUEL_CAR_SESSION_ACTIVE'),
      );
      expect(failureOf(await repo.deleteCar('c1')).code, FuelErrorCode.carBusy);
    });

    test('a duplicate plate on a server without B-18 (500) → unknown', () async {
      h.adapter.on('POST /cars', Reply.error(500, 'Internal server error'));
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.unknown);
    });

    test('no signed-in user → forbidden, nothing sent', () async {
      when(() => auth.getUserId()).thenAnswer((_) async => null);
      expect(failureOf(await repo.addCar(draft())).code, FuelErrorCode.forbidden);
      expect(h.adapter.calls, isEmpty);
    });
  });

  test('refreshCar decides owner or driver from the owner id', () async {
    h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'o1')));
    expect(carOf(await repo.refreshCar('c1')).relation, CarRelation.owner);
    h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'someone')));
    expect(carOf(await repo.refreshCar('c1')).relation, CarRelation.driver);
  });

  test('refreshCar keeps the cached category when the car has none', () async {
    h.adapter.on('GET /cars/owner/o1', Reply.ok([car(category: 'business')]));
    await repo.refreshOwnedCars();
    h.adapter.on('GET /cars/c1', Reply.ok(car()));
    expect(
      carOf(await repo.refreshCar('c1')).ownershipCategory,
      OwnershipCategory.business,
    );
  });
}
