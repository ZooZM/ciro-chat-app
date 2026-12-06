import 'package:injectable/injectable.dart';

import '../models/fuel_json.dart';
import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/driver-invitations`, `/owner-drivers` and the per-car driver removal
/// (contracts §4 – §6). The app never calls `GET /driver-invitations`: that
/// is the admin list.
@lazySingleton
class DriversRemoteDataSource {
  DriversRemoteDataSource(this._api);

  final FuelApi _api;

  Future<Map<String, dynamic>?> invite({
    required String ownerId,
    required String driverId,
    required String carId,
  }) async {
    final data = await _api.post(
      '/driver-invitations',
      body: {'owner': ownerId, 'driver': driverId, 'car': carId},
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }

  /// `PUT /driver-invitations/:id/accept` → `data: null`.
  Future<void> accept(String id) => _api.put(
    '/driver-invitations/$id/accept',
    op: FuelOperation.invitation,
  );

  Future<void> reject(String id) => _api.put(
    '/driver-invitations/$id/reject',
    op: FuelOperation.invitation,
  );

  Future<void> cancel(String id) =>
      _api.delete('/driver-invitations/$id', op: FuelOperation.invitation);

  Future<List<Map<String, dynamic>>> received() async => readMapList(
    await _api.get(
      '/driver-invitations/received',
      op: FuelOperation.invitation,
    ),
  );

  Future<List<Map<String, dynamic>>> sent() async => readMapList(
    await _api.get('/driver-invitations/sent', op: FuelOperation.invitation),
  );

  /// `GET /owner-drivers/owner/:ownerId`; a 404 surfaces as a failure.
  Future<Map<String, dynamic>?> ownerDrivers(String ownerId) async {
    final data = await _api.get(
      '/owner-drivers/owner/$ownerId',
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }

  /// `DELETE /cars/:carId/drivers/:driverId` → the car.
  Future<Map<String, dynamic>?> removeDriver(
    String carId,
    String driverId,
  ) async {
    final data = await _api.delete(
      '/cars/$carId/drivers/$driverId',
      op: FuelOperation.invitation,
    );
    return data is Map<String, dynamic> ? data : null;
  }
}
