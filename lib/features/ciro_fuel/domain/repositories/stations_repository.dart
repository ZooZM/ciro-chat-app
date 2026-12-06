import 'package:fpdart/fpdart.dart';

import '../entities/fuel_failure.dart';
import '../entities/fuel_prices.dart';
import '../entities/station.dart';

abstract interface class StationsRepository {
  Stream<List<Station>> watchStations();
  Stream<FuelPrices?> watchPrices();

  Future<Either<FuelFailure, List<Station>>> refreshStations();
  Future<Either<FuelFailure, FuelPrices>> refreshPrices();

  /// Cache first, then the network (`notFound` when the server has none).
  Future<Either<FuelFailure, Station>> getStation(String id);

  /// When the collection (`stations` or `prices`) last came from the server.
  Future<DateTime?> lastSyncedAt(String collection);
}
