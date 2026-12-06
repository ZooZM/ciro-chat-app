import 'package:fpdart/fpdart.dart';

import '../entities/fuel_enums.dart';
import '../entities/fuel_failure.dart';
import '../entities/fuel_session.dart';
import '../entities/readings.dart';

/// The fueling session. Writes are online-only (constitution III); reads go
/// network → `ciro_fuel.db` → [watchSession].
abstract interface class FuelSessionRepository {
  /// Starts a session from a tag id (tap or car QR) and the phone position.
  Future<Either<FuelFailure, StartedSession>> start({
    required String tagId,
    required double lat,
    required double lng,
  });

  Future<Either<FuelFailure, FuelSession>> sendDashboardBefore(
    String id,
    DashboardReading reading,
    EvidencePhoto evidence,
  );

  /// [carFuelType] is always the car's (FR-041).
  Future<Either<FuelFailure, FuelSession>> sendPumpReading(
    String id,
    PumpReading reading,
    FuelType carFuelType,
    EvidencePhoto evidence,
  );

  Future<Either<FuelFailure, FuelSession>> sendDashboardAfter(
    String id,
    DashboardReading reading,
    int tankLevelMl,
    EvidencePhoto evidence,
  );

  Future<Either<FuelFailure, FuelSession>> complete(String id);

  /// `GET :id` → cache. The Cubits follow [watchSession], not this result.
  Future<Either<FuelFailure, FuelSession>> refreshSession(String id);

  /// B-13: the caller's open session, or `null`. Written to the cache.
  Future<Either<FuelFailure, StartedSession?>> restoreActive();

  /// The session remembered on this phone (FR-056), without the network.
  Future<StartedSession?> cachedActive();

  /// The cached session and its transaction, again after every cache write.
  Stream<StartedSession?> watchSession(String id);

  /// Deletes the remembered session once its result screen is done.
  Future<void> releaseSession(String id);
}
