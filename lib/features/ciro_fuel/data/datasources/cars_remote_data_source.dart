import 'package:injectable/injectable.dart';

import '../models/fuel_json.dart';
import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/cars`, `/car-ownerships` and the photo upload (contracts §2, §3, §9).
@lazySingleton
class CarsRemoteDataSource {
  CarsRemoteDataSource(this._api);

  final FuelApi _api;

  Future<Map<String, dynamic>?> getCar(String id) async {
    final data = await _api.get('/cars/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `GET /cars/owner/:ownerId`.
  Future<List<Map<String, dynamic>>> ownerCars(String ownerId) async {
    final data = await _api.get('/cars/owner/$ownerId', op: FuelOperation.car);
    return readMapList(data);
  }

  /// `GET /cars/driving`: the cars I drive, with the owner populated.
  Future<List<Map<String, dynamic>>> drivingCars() async {
    final data = await _api.get('/cars/driving', op: FuelOperation.car);
    return readMapList(data);
  }

  /// `POST /cars`. [body] carries `owner` = the signed-in user.
  Future<Map<String, dynamic>?> createCar(Map<String, Object?> body) async {
    final data = await _api.post('/cars', body: body, op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `PUT /cars/:id`. The body never carries `owner`.
  Future<Map<String, dynamic>?> updateCar(
    String id,
    Map<String, Object?> body,
  ) async {
    final data = await _api.put('/cars/$id', body: body, op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `DELETE /cars/:id` → the deleted car.
  Future<Map<String, dynamic>?> deleteCar(String id) async {
    final data = await _api.delete('/cars/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }

  /// `POST /chat/upload` (multipart `file`) → the stored file's URL path.
  Future<String?> uploadPhoto(String filePath, String filename) async {
    final data = await _api.multipart(
      '/chat/upload',
      filePath: filePath,
      filename: filename,
      op: FuelOperation.car,
    );
    if (data is! Map) return null;
    final url = data['fileUrl'] ?? data['url'];
    return url?.toString();
  }

  /// `GET /car-ownerships/owner/:ownerId`.
  Future<List<Map<String, dynamic>>> ownerships(String ownerId) async {
    final data = await _api.get(
      '/car-ownerships/owner/$ownerId',
      op: FuelOperation.car,
    );
    return readMapList(data);
  }

  Future<Map<String, dynamic>?> createOwnership({
    required String ownerId,
    required String carId,
    required String category,
  }) async {
    final data = await _api.post(
      '/car-ownerships',
      body: {'owner': ownerId, 'car': carId, 'category': category},
      op: FuelOperation.car,
    );
    return data is Map<String, dynamic> ? data : null;
  }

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

  /// `DELETE /car-ownerships/:id` → the record or `null`.
  Future<Map<String, dynamic>?> deleteOwnership(String id) async {
    final data = await _api.delete('/car-ownerships/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }
}
