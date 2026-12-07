import 'package:injectable/injectable.dart';

import 'fuel_api.dart';

/// `/ciro-fuel-transactions` (API.md §10). Ids are UUIDs.
@lazySingleton
class TransactionsRemoteDataSource {
  TransactionsRemoteDataSource(this._api);

  final FuelApi _api;

  /// `GET /ciro-fuel-transactions/me`, every page: the fuel I paid for as
  /// the car owner, newest first.
  Future<List<Map<String, dynamic>>> mine() =>
      _api.getAll('/ciro-fuel-transactions/me');

  /// `GET /ciro-fuel-transactions/me/driven`, the first page: the fuel I
  /// pumped as the driver, newest first. A session that was just accepted
  /// is on it.
  Future<List<Map<String, dynamic>>> recentDriven({int limit = 20}) async =>
      (await _api.getPage(
        '/ciro-fuel-transactions/me/driven',
        limit: limit,
      )).items;

  Future<Map<String, dynamic>?> transaction(String id) async {
    final data = await _api.get('/ciro-fuel-transactions/$id');
    return data is Map<String, dynamic> ? data : null;
  }
}
