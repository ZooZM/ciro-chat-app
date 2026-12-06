import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/cars_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_ownership_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../repositories/repo_test_harness.dart';

Map<String, dynamic> record(String id, String car, String category, String at) =>
    {
      'id': id,
      'ownerId': 'o1',
      'carId': car,
      'category': category,
      'createdAt': at,
      'updatedAt': at,
    };

void main() {
  test('a car ownership record', () {
    final r = CarOwnershipModel.fromJson(
      record('r1', 'c1', 'family', '2026-05-01T08:00:00.000Z'),
    );
    expect(r.id, 'r1');
    expect(r.carId, 'c1');
    expect(r.ownerId, 'o1');
    expect(r.category, OwnershipCategory.family);
  });

  test('an unknown category reads as null, not an error', () {
    final r = CarOwnershipModel.fromJson(
      record('r1', 'c1', 'fleet', '2026-05-01T08:00:00.000Z'),
    );
    expect(r.category, isNull);
  });

  test('several records for one car: the newest updatedAt wins', () {
    final records = [
      record('r1', 'c1', 'private', '2026-05-01T08:00:00.000Z'),
      record('r3', 'c1', 'business', '2026-05-03T08:00:00.000Z'),
      record('r2', 'c1', 'family', '2026-05-02T08:00:00.000Z'),
      record('r4', 'c2', 'family', '2026-05-01T08:00:00.000Z'),
    ].map(CarOwnershipModel.fromJson);
    final newest = CarOwnershipModel.newestPerCar(records);
    expect(newest['c1']!.id, 'r3');
    expect(newest['c1']!.category, OwnershipCategory.business);
    expect(newest['c2']!.id, 'r4');
  });

  group('over the wire', () {
    late RepoHarness h;
    late CarsRemoteDataSource remote;

    setUp(() async {
      h = await RepoHarness.create();
      remote = h.cars;
    });
    tearDown(() => h.dispose());

    test('GET /cars/owner/:ownerId is a list of cars', () async {
      h.adapter.on('GET /cars/owner/o1', Reply.ok([carJson(ownerId: 'o1')]));
      final list = await remote.ownerCars('o1');
      expect(list, hasLength(1));
      expect(CarModel.fromJson(list.first).brand, 'Toyota');
    });

    test('the car-ownerships list', () async {
      h.adapter.on(
        'GET /car-ownerships/owner/o1',
        Reply.ok([record('r1', 'c1', 'family', '2026-05-01T08:00:00.000Z')]),
      );
      final list = await remote.ownerships('o1');
      expect(CarOwnershipModel.fromJson(list.single).category,
          OwnershipCategory.family);
    });

    test('DELETE /car-ownerships/:id returns the record, or null', () async {
      h.adapter.on(
        'DELETE /car-ownerships/r1',
        Reply.ok(record('r1', 'c1', 'family', '2026-05-01T08:00:00.000Z')),
      );
      h.adapter.on('DELETE /car-ownerships/r2', Reply.ok(null));
      expect((await remote.deleteOwnership('r1'))!['id'], 'r1');
      expect(await remote.deleteOwnership('r2'), isNull);
    });

    test('POST /chat/upload gives the stored file URL', () async {
      h.adapter.on(
        'POST /chat/upload',
        Reply.ok({
          'fileUrl': '/uploads/9f1.jpg',
          'fileName': 'car.jpg',
          'fileSize': 1,
          'mimeType': 'image/jpeg',
        }),
      );
      final file = h.evidenceFile('car');
      expect(await remote.uploadPhoto(file.path, 'car.jpg'), '/uploads/9f1.jpg');
    });

    test('an upload answer with no URL is null', () async {
      h.adapter.on('POST /chat/upload', Reply.ok({'fileName': 'x'}));
      final file = h.evidenceFile('car2');
      expect(await remote.uploadPhoto(file.path, 'x.jpg'), isNull);
    });
  });
}
