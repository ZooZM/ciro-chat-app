import 'package:injectable/injectable.dart';

import '../models/fuel_json.dart';
import 'fuel_api.dart';

/// `GET /ciro-fuel-transactions/owner/:ownerId` and `GET /:id` (contracts §7).
@lazySingleton
class TransactionsRemoteDataSource {
  TransactionsRemoteDataSource(this._api);

  final FuelApi _api;

  /// Unsorted and unpaged today (B-20 adds both).
  Future<List<Map<String, dynamic>>> ownerTransactions(String ownerId) async =>
      readMapList(await _api.get('/ciro-fuel-transactions/owner/$ownerId'));

  Future<Map<String, dynamic>?> transaction(String id) async {
    final data = await _api.get('/ciro-fuel-transactions/$id');
    return data is Map<String, dynamic> ? data : null;
  }
}
