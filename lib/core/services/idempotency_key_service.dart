import 'package:injectable/injectable.dart';
import 'package:uuid/uuid.dart';

/// Creates `Idempotency-Key` values (uuid v4) for money-moving requests.
/// A key is made once per user intent and reused when that same intent is
/// retried, so the backend answers a repeat with the original result.
@lazySingleton
class IdempotencyKeyService {
  const IdempotencyKeyService();

  String next() => const Uuid().v4();
}
