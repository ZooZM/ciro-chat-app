import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/home_side.dart';
import '../../domain/repositories/fuel_preferences_repository.dart';
import '../datasources/fuel_local_data_source.dart';

@LazySingleton(as: FuelPreferencesRepository)
class FuelPreferencesRepositoryImpl implements FuelPreferencesRepository {
  FuelPreferencesRepositoryImpl(this._local);

  final FuelLocalDataSource _local;

  @visibleForTesting
  static const homeSideKey = 'fuel_home_side';

  @override
  Future<FuelHomeSide?> homeSide() async {
    try {
      final value = await _local.readPref(homeSideKey);
      return FuelHomeSide.values.asNameMap()[value];
    } catch (e) {
      // A lost preference only means home opens on its default side.
      debugPrint('[FuelPreferences] read failed: $e');
      return null;
    }
  }

  @override
  Future<void> saveHomeSide(FuelHomeSide side) async {
    try {
      await _local.writePref(homeSideKey, side.name);
    } catch (e) {
      debugPrint('[FuelPreferences] save failed: $e');
    }
  }
}
