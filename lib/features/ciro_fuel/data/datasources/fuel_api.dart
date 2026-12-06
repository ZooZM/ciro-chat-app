import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';
import '../../domain/entities/fuel_failure.dart';
import '../models/fuel_json.dart';
import 'fuel_error_mapper.dart';

/// HTTP helper for every Ciro Fuel remote data source. It rides on
/// [DioClient] (base URL, Bearer token, refresh on 401), unwraps the
/// `{ success, data }` envelope and throws a [FuelFailure] on any error.
@lazySingleton
class FuelApi {
  FuelApi(this._client);

  final DioClient _client;

  Dio get _dio => _client.dio;

  Future<dynamic> get(String path,
          {Map<String, dynamic>? query,
          FuelOperation op = FuelOperation.read}) =>
      _send(op, () => _dio.get<dynamic>(path, queryParameters: query));

  Future<dynamic> post(String path,
          {Object? body,
          Map<String, String>? headers,
          FuelOperation op = FuelOperation.read}) =>
      _send(
          op,
          () => _dio.post<dynamic>(path,
              data: body, options: Options(headers: headers)));

  Future<dynamic> put(String path,
          {Object? body, FuelOperation op = FuelOperation.read}) =>
      _send(op, () => _dio.put<dynamic>(path, data: body));

  Future<dynamic> patch(String path,
          {Object? body, FuelOperation op = FuelOperation.read}) =>
      _send(op, () => _dio.patch<dynamic>(path, data: body));

  Future<dynamic> delete(String path, {FuelOperation op = FuelOperation.read}) =>
      _send(op, () => _dio.delete<dynamic>(path));

  /// `multipart/form-data` with one JPEG `file` part plus string fields.
  Future<dynamic> multipart(
    String path, {
    required String filePath,
    required String filename,
    Map<String, String> fields = const {},
    String fileField = 'file',
    String mimeType = 'image/jpeg',
    FuelOperation op = FuelOperation.step,
  }) async {
    final parts = mimeType.split('/');
    final form = FormData();
    form.files.add(MapEntry(
      fileField,
      await MultipartFile.fromFile(
        filePath,
        filename: filename,
        contentType: DioMediaType(parts[0], parts[1]),
      ),
    ));
    fields.forEach((k, v) => form.fields.add(MapEntry(k, v)));
    return _send(
      op,
      () => _dio.post<dynamic>(
        path,
        data: form,
        options: Options(contentType: 'multipart/form-data'),
      ),
    );
  }

  Future<dynamic> _send(
    FuelOperation op,
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final response = await call();
      return unwrap(response.data, op: op);
    } on DioException catch (e) {
      throw FuelErrorMapper.fromDio(e, op: op);
    }
  }

  /// `{ success, data }` → `data` (nested maps copied with `Map.from`).
  static dynamic unwrap(dynamic body, {FuelOperation op = FuelOperation.read}) {
    if (body is Map && body.containsKey('success')) {
      if (body['success'] == false) {
        throw FuelErrorMapper.fromResponse(
            body['statusCode'] is int ? body['statusCode'] as int : null, body,
            op: op);
      }
      return _deepCopy(body['data']);
    }
    return _deepCopy(body);
  }

  static dynamic _deepCopy(dynamic v) {
    if (v is Map) {
      return readMap(v)!.map((k, val) => MapEntry(k, _deepCopy(val)));
    }
    if (v is List) return v.map(_deepCopy).toList();
    return v;
  }
}
