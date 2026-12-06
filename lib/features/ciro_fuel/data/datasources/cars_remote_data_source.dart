import 'package:injectable/injectable.dart';

import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// Only `getCar(id)` for now (`GET /cars/:id`, which works after B-04).
@lazySingleton
class CarsRemoteDataSource {
  CarsRemoteDataSource(this._api);

  final FuelApi _api;

  Future<Map<String, dynamic>?> getCar(String id) async {
    final data = await _api.get('/cars/$id', op: FuelOperation.car);
    return data is Map<String, dynamic> ? data : null;
  }
}
