import 'package:injectable/injectable.dart';

import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/cars` and `/car-ownerships`, the caller's own routes only (API.md §5,
/// §6). The caller is the token's user: no route takes it in the body.
@lazySingleton
class CarsRemoteDataSource {
  CarsRemoteDataSource(this._api);

  final FuelApi _api;

  /// `GET /cars/:id`: the full car for its main owner, the restricted one
  /// (no `driverIds`, `gpsId`, `nfcId`) for a co-owner or a driver.
  Future<Map<String, dynamic>?> getCar(String id) async {
    final data = await _api.get('/cars/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `GET /cars/me`, every page: the cars I own.
  Future<List<Map<String, dynamic>>> ownedCars() =>
      _api.getAll('/cars/me', op: FuelOperation.car);

  /// `GET /cars/me/driving`, every page: the cars I drive (restricted).
  Future<List<Map<String, dynamic>>> drivingCars() =>
      _api.getAll('/cars/me/driving', op: FuelOperation.car);

  /// `POST /cars`. [body] holds the car fields only: the server sets the
  /// owner (the caller) and the image, and a field it doesn't know is a 400.
  Future<Map<String, dynamic>?> createCar(Map<String, Object?> body) async {
    final data = await _api.post('/cars', body: body, op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `PUT /cars/:id`, the same fields as create, all optional.
  Future<Map<String, dynamic>?> updateCar(
    String id,
    Map<String, Object?> body,
  ) async {
    final data = await _api.put('/cars/$id', body: body, op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `DELETE /cars/:id/tag` (B-26): unpairs the car's tag → the car.
  Future<Map<String, dynamic>?> unpairTag(String id) async {
    final data = await _api.delete('/cars/$id/tag', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `DELETE /cars/:id` → the deleted car.
  Future<Map<String, dynamic>?> deleteCar(String id) async {
    final data = await _api.delete('/cars/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `GET /car-ownerships/me`, every page: my ownership records, one per car
  /// I own or co-own, each with its category.
  Future<List<Map<String, dynamic>>> myOwnerships() =>
      _api.getAll('/car-ownerships/me', op: FuelOperation.car);

  /// `PATCH /car-ownerships/:id`: changes my category for that car.
  Future<Map<String, dynamic>?> patchOwnership(
    String id,
    String category,
  ) async {
    final data = await _api.patch(
      '/car-ownerships/$id',
      body: {'category': category},
      op: FuelOperation.car,
    );
    return data is Map<String, dynamic> ? data : null;
  }
}
