import 'package:injectable/injectable.dart';

import 'fuel_api.dart';

/// `GET /stations`, `/stations/:id` and `/fuel-prices` (API.md §3, §4).
@lazySingleton
class StationsRemoteDataSource {
  StationsRemoteDataSource(this._api);

  final FuelApi _api;

  /// `GET /stations`, every page: the active stations.
  Future<List<Map<String, dynamic>>> stations() => _api.getAll('/stations');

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
