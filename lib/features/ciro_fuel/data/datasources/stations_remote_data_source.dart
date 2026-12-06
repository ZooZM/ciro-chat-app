import 'package:injectable/injectable.dart';

import 'fuel_api.dart';

/// `GET /stations`, `/stations/:id` and `/fuel-prices` (contracts §6).
@lazySingleton
class StationsRemoteDataSource {
  StationsRemoteDataSource(this._api);

  final FuelApi _api;

  Future<List<Map<String, dynamic>>> stations() async {
    final data = await _api.get('/stations');
    return data is List
        ? data.whereType<Map<String, dynamic>>().toList()
        : const [];
  }

  /// `null` when the server answers `data: null`.
  Future<Map<String, dynamic>?> station(String id) async {
    final data = await _api.get('/stations/$id');
    return data is Map<String, dynamic> ? data : null;
  }

  Future<Map<String, dynamic>?> prices() async {
    final data = await _api.get('/fuel-prices');
    return data is Map<String, dynamic> ? data : null;
  }
}
