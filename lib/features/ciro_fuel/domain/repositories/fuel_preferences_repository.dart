import '../entities/home_side.dart';

/// Choices kept on this phone only. Never sent to the server.
abstract interface class FuelPreferencesRepository {
  /// The Fuel home side picked last (FR-002), or `null` before the first pick.
  Future<FuelHomeSide?> homeSide();

  Future<void> saveHomeSide(FuelHomeSide side);
}
