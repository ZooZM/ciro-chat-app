import 'package:fpdart/fpdart.dart';

import '../entities/car.dart';
import '../entities/car_draft.dart';
import '../entities/fuel_enums.dart';
import '../entities/fuel_failure.dart';

/// The owner's cars. The cache is the source for the screens (`watch*`);
/// every write goes to the server first and is never queued (constitution III).
abstract interface class CarsRepository {
  /// Cars the signed-in user owns, from the cache.
  Stream<List<Car>> watchOwnedCars();

  /// Cars the signed-in user drives for someone else, from the cache.
  Stream<List<Car>> watchDrivingCars();

  /// `GET /cars/driving`, written to the cache (relation driver).
  Future<Either<FuelFailure, List<Car>>> refreshDrivingCars();

  /// One cached car (owned or driven), or `null`.
  Stream<Car?> watchCar(String id);

  Future<Either<FuelFailure, List<Car>>> refreshOwnedCars();

  /// `GET /cars/:id`, written to the cache.
  Future<Either<FuelFailure, Car>> refreshCar(String id);

  /// Uploads the picked photo when there is one, then creates the car.
  Future<Either<FuelFailure, Car>> addCar(CarDraft draft);

  /// Uploads a new photo when one was picked, then updates the car.
  Future<Either<FuelFailure, Car>> updateCar(String id, CarDraft draft);

  Future<Either<FuelFailure, Car>> changeCategory(
    Car car,
    OwnershipCategory category,
  );

  Future<Either<FuelFailure, Unit>> deleteCar(String id);

  /// When the owner's cars last came from the server.
  Future<DateTime?> lastSyncedAt();
}
