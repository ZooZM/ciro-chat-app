import 'package:injectable/injectable.dart';

import '../models/step_request_builder.dart';
import 'fuel_api.dart';
import 'fuel_error_mapper.dart';

/// `/payment-verification` (contracts/rest-api.md §1). Returns the raw
/// `PaymentVerificationResponseDto` maps; the repository parses and caches.
@lazySingleton
class SessionRemoteDataSource {
  SessionRemoteDataSource(this._api);

  final FuelApi _api;

  Future<Map<String, dynamic>> start({
    required String tagId,
    required double lat,
    required double lng,
  }) async => _map(
    await _api.post(
      '/payment-verification',
      body: {'nfcId': tagId, 'lat': lat, 'lng': lng},
      op: FuelOperation.start,
    ),
  );

  Future<Map<String, dynamic>> get(String id) async =>
      _map(await _api.get('/payment-verification/$id'));

  /// B-13. `null` when the caller has no open session.
  Future<Map<String, dynamic>?> active() async {
    final data = await _api.get('/payment-verification/active');
    return data is Map<String, dynamic> ? data : null;
  }

  Future<Map<String, dynamic>> step(StepRequest r) async => _map(
    await _api.multipart(
      r.path,
      filePath: r.filePath,
      filename: r.filename,
      fields: r.fields,
      op: FuelOperation.step,
    ),
  );

  Future<Map<String, dynamic>> complete(String id) async => _map(
    await _api.post(
      '/payment-verification/$id/complete',
      op: FuelOperation.complete,
    ),
  );

  /// B-14: the driver gives the session up. Idempotent on the server.
  Future<Map<String, dynamic>> cancel(String id) async =>
      _map(await _api.post('/payment-verification/$id/cancel'));

  /// `type` ∈ `dashboard-before` | `pump` | `dashboard-after` (§1.7).
  String imagePath(String id, String type) =>
      '/payment-verification/$id/images/$type';

  static Map<String, dynamic> _map(dynamic data) =>
      data is Map<String, dynamic> ? data : <String, dynamic>{};
}
