import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../auth/data/datasources/auth_local_data_source.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/car_draft.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/rules/car_input_rules.dart';
import '../../domain/rules/plate_rules.dart';
import '../datasources/cars_remote_data_source.dart';
import '../datasources/fuel_local_data_source.dart';
import '../models/car_model.dart';
import '../models/car_ownership_model.dart';
import '../models/fuel_enum_codec.dart';
import 'table_watch.dart';

@LazySingleton(as: CarsRepository)
class CarsRepositoryImpl implements CarsRepository {
  CarsRepositoryImpl(this._remote, this._local, this._auth);

  final CarsRemoteDataSource _remote;
  final FuelLocalDataSource _local;
  final AuthLocalDataSource _auth;

  static const String syncKey = 'cars_owner';
  static const String drivingSyncKey = 'cars_driving';

  // ── reads: the cache ──────────────────────────────────────────────────

  @override
  Stream<List<Car>> watchOwnedCars() => watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'relation = ?',
          whereArgs: [CarRelation.owner.name],
          orderBy: 'brand COLLATE NOCASE, model COLLATE NOCASE',
        );
        return rows.map(CarModel.fromRow).toList();
      });

  @override
  Stream<List<Car>> watchDrivingCars() =>
      watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'relation = ?',
          whereArgs: [CarRelation.driver.name],
          orderBy: 'brand COLLATE NOCASE, model COLLATE NOCASE',
        );
        return rows.map(CarModel.fromRow).toList();
      });

  @override
  Stream<Car?> watchCar(String id) => watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'id = ?',
          whereArgs: [id],
        );
        return rows.isEmpty ? null : CarModel.fromRow(rows.first);
      });

  @override
  Future<DateTime?> lastSyncedAt() => _local.lastSyncedAt(syncKey);

  // ── refresh ───────────────────────────────────────────────────────────

  @override
  Future<Either<FuelFailure, List<Car>>> refreshOwnedCars() => _guard(() async {
        final ownerId = await _ownerId();
        final raw = await _remote.ownerCars(ownerId);
        var cars = [for (final j in raw) CarModel.fromJson(j)];
        cars = await _withLegacyCategories(ownerId, cars);
        await _local.replace(
          FuelTable.cars,
          [for (final c in cars) CarModel.toRow(c)],
          where: 'relation = ?',
          whereArgs: [CarRelation.owner.name],
        );
        await _local.markSynced(syncKey);
        return cars;
      });

  /// Before B-17 the category lives in `car-ownerships`: the newest record of
  /// each car fills in cars that arrive without one (R24).
  Future<List<Car>> _withLegacyCategories(String ownerId, List<Car> cars) async {
    if (cars.every((c) => c.ownershipCategory != null)) return cars;
    try {
      final records = CarOwnershipModel.newestPerCar(
        (await _remote.ownerships(ownerId)).map(CarOwnershipModel.fromJson),
      );
      return [
        for (final c in cars)
          c.ownershipCategory != null || records[c.id] == null
              ? c
              : c.copyWith(
                  ownershipCategory: records[c.id]!.category,
                  ownershipRecordId: records[c.id]!.id,
                ),
      ];
    } on FuelFailure catch (f) {
      debugPrint('[CarsRepository] car-ownerships skipped: ${f.code.name}');
      return cars;
    }
  }

  @override
  Future<Either<FuelFailure, List<Car>>> refreshDrivingCars() => _guard(() async {
        final raw = await _remote.drivingCars();
        final cars = [
          for (final j in raw)
            CarModel.fromJson(j, relation: CarRelation.driver),
        ];
        await _local.replace(
          FuelTable.cars,
          [for (final c in cars) CarModel.toRow(c)],
          where: 'relation = ?',
          whereArgs: [CarRelation.driver.name],
        );
        await _local.markSynced(drivingSyncKey);
        return cars;
      });

  @override
  Future<Either<FuelFailure, Car>> refreshCar(String id) => _guard(() async {
        final json = await _remote.getCar(id);
        if (json == null) throw const FuelFailure(FuelErrorCode.notFound);
        final me = await _auth.getUserId();
        final cached = await _cached(id);
        var car = CarModel.fromJson(
          json,
          relation: me != null && readOwner(json) == me
              ? CarRelation.owner
              : CarRelation.driver,
        );
        if (car.ownershipCategory == null && cached != null) {
          car = car.copyWith(
            ownershipCategory: cached.ownershipCategory,
            ownershipRecordId: cached.ownershipRecordId,
          );
        }
        await _local.upsert(FuelTable.cars, [CarModel.toRow(car)]);
        return car;
      });

  @visibleForTesting
  static String readOwner(Map<String, dynamic> json) =>
      (json['ownerId'] ?? (json['owner'] is Map ? (json['owner'] as Map)['id'] : null) ?? '')
          .toString();

  // ── writes: the server first ──────────────────────────────────────────

  @override
  Future<Either<FuelFailure, Car>> addCar(CarDraft draft) => _guard(() async {
        final ownerId = await _ownerId();
        final photo = await _photoUrl(draft);
        final raw = await _remote.createCar({
          ..._body(draft, photo),
          'owner': ownerId,
          'ownershipCategory': FuelEnumCodec.ownershipToWire(draft.ownershipCategory),
        });
        if (raw == null) throw const FuelFailure(FuelErrorCode.unknown);
        return _store(raw, fallbackCategory: draft.ownershipCategory);
      });

  @override
  Future<Either<FuelFailure, Car>> updateCar(String id, CarDraft draft) =>
      _guard(() async {
        final photo = await _photoUrl(draft);
        final raw = await _remote.updateCar(id, _body(draft, photo));
        if (raw == null) throw const FuelFailure(FuelErrorCode.notFound);
        final cached = await _cached(id);
        return _store(
          raw,
          fallbackCategory: cached?.ownershipCategory,
          recordId: cached?.ownershipRecordId,
        );
      });

  @override
  Future<Either<FuelFailure, Car>> changeCategory(
    Car car,
    OwnershipCategory category,
  ) => _guard(() async {
        final wire = FuelEnumCodec.ownershipToWire(category);
        if (car.ownershipRecordId != null) {
          // A server without B-17: the record carries the category.
          await _remote.patchOwnership(car.ownershipRecordId!, wire);
          final updated = car.copyWith(ownershipCategory: category);
          await _local.upsert(FuelTable.cars, [CarModel.toRow(updated)]);
          return updated;
        }
        final raw = await _remote.updateCar(car.id, {'ownershipCategory': wire});
        if (raw == null) throw const FuelFailure(FuelErrorCode.notFound);
        return _store(raw, fallbackCategory: category);
      });

  @override
  Future<Either<FuelFailure, Unit>> deleteCar(String id) => _guard(() async {
        await _remote.deleteCar(id);
        await _local.delete(FuelTable.cars, where: 'id = ?', whereArgs: [id]);
        return unit;
      });

  // ── helpers ───────────────────────────────────────────────────────────

  Future<String> _ownerId() async {
    final id = await _auth.getUserId();
    if (id == null || id.isEmpty) {
      throw const FuelFailure(FuelErrorCode.forbidden, message: 'no user');
    }
    return id;
  }

  Future<Car?> _cached(String id) async {
    final rows = await _local.read(
      FuelTable.cars,
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : CarModel.fromRow(rows.first);
  }

  Future<Car> _store(
    Map<String, dynamic> raw, {
    OwnershipCategory? fallbackCategory,
    String? recordId,
  }) async {
    var car = CarModel.fromJson(raw);
    if (car.ownershipCategory == null) {
      car = car.copyWith(
        ownershipCategory: fallbackCategory,
        ownershipRecordId: recordId,
      );
    }
    await _local.upsert(FuelTable.cars, [CarModel.toRow(car)]);
    return car;
  }

  /// The URL to send: a fresh upload when a photo was picked, else the one
  /// the car already has.
  Future<String> _photoUrl(CarDraft draft) async {
    final local = draft.localPhotoPath;
    if (local != null) {
      final name = local.split(RegExp(r'[\\/]')).last;
      final url = await _remote.uploadPhoto(local, name);
      if (url == null) throw const FuelFailure(FuelErrorCode.imageRejected);
      return url;
    }
    final existing = draft.uploadedPhotoUrl;
    if (existing == null) throw const FuelFailure(FuelErrorCode.invalidInput);
    return existing;
  }

  Map<String, Object?> _body(CarDraft d, String photoUrl) {
    final plate = PlateRules.validate(d.plateInput);
    final tank = CarInputRules.parseLiters(d.tankCapacityInput);
    final km = CarInputRules.parseKm(d.lifetimeKmInput);
    if (!plate.isValid ||
        !tank.isValid ||
        !km.isValid ||
        d.vehicleCategory == null ||
        d.fuelType == null) {
      throw const FuelFailure(FuelErrorCode.invalidInput);
    }
    return {
      'brand': d.brand.trim(),
      'model': d.model.trim(),
      'licensePlate': plate.normalized,
      'vehicleCategory': FuelEnumCodec.vehicleCategoryToWire(d.vehicleCategory!),
      'fuelType': FuelEnumCodec.fuelTypeToWire(d.fuelType!),
      'lifeTimeKilometers': km.value,
      'tankCapacity': tank.value! / 1000,
      'image': photoUrl,
    };
  }

  Future<Either<FuelFailure, T>> _guard<T>(Future<T> Function() body) async {
    try {
      return right(await body());
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
