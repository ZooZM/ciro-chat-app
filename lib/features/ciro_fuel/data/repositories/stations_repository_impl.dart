import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_prices.dart';
import '../../domain/entities/station.dart';
import '../../domain/repositories/stations_repository.dart';
import '../datasources/fuel_local_data_source.dart';
import '../datasources/stations_remote_data_source.dart';
import '../models/fuel_prices_model.dart';
import '../models/station_model.dart';

@LazySingleton(as: StationsRepository)
class StationsRepositoryImpl implements StationsRepository {
  StationsRepositoryImpl(this._remote, this._local);

  final StationsRemoteDataSource _remote;
  final FuelLocalDataSource _local;

  @override
  Stream<List<Station>> watchStations() =>
      _watch(FuelTable.stations, _readStations);

  @override
  Stream<FuelPrices?> watchPrices() => _watch(FuelTable.prices, _readPrices);

  Stream<T> _watch<T>(FuelTable table, Future<T> Function() read) {
    late final StreamController<T> controller;
    StreamSubscription<FuelTable>? sub;
    var chain = Future<void>.value();
    Future<void> emit() async {
      final v = await read();
      if (!controller.isClosed) controller.add(v);
    }

    controller = StreamController<T>(
      onListen: () {
        sub = _local
            .watch(table)
            .listen((_) => chain = chain.then((_) => emit()));
        chain = chain.then((_) => emit());
      },
      onCancel: () => sub?.cancel(),
    );
    return controller.stream;
  }

  Future<List<Station>> _readStations() async => (await _local.read(
    FuelTable.stations,
  )).map(StationModel.fromRow).toList();

  Future<FuelPrices?> _readPrices() async =>
      FuelPricesModel.fromRows(await _local.read(FuelTable.prices));

  @override
  Future<Either<FuelFailure, List<Station>>> refreshStations() async {
    try {
      final list = (await _remote.stations())
          .map(StationModel.fromJson)
          .toList();
      await _local.replace(FuelTable.stations, [
        for (final s in list) StationModel.toRow(s),
      ]);
      await _local.markSynced('stations');
      return right(list);
    } on FuelFailure catch (f) {
      return left(f);
    }
  }

  @override
  Future<Either<FuelFailure, FuelPrices>> refreshPrices() async {
    try {
      final json = await _remote.prices();
      if (json == null)
        return left(const FuelFailure(FuelErrorCode.pricesUnavailable));
      final prices = FuelPricesModel.fromJson(json);
      if (prices.priceMilli.isEmpty) {
        return left(const FuelFailure(FuelErrorCode.pricesUnavailable));
      }
      await _local.replace(FuelTable.prices, FuelPricesModel.toRows(prices));
      await _local.markSynced('prices');
      return right(prices);
    } on FuelFailure catch (f) {
      // Prices never set or not served: a 404, 500 or 503 depending on the
      // server (G-33; API.md lists no error for this read).
      if (const {404, 500, 503}.contains(f.statusCode)) {
        return left(
          FuelFailure(
            FuelErrorCode.pricesUnavailable,
            statusCode: f.statusCode,
          ),
        );
      }
      return left(f);
    }
  }

  @override
  Future<Either<FuelFailure, Station>> getStation(String id) async {
    try {
      final rows = await _local.read(
        FuelTable.stations,
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) return right(StationModel.fromRow(rows.first));
    } catch (e) {
      debugPrint('[StationsRepository] cache read: $e');
    }
    try {
      final json = await _remote.station(id);
      if (json == null) return left(const FuelFailure(FuelErrorCode.notFound));
      final station = StationModel.fromJson(json);
      await _local.upsert(FuelTable.stations, [StationModel.toRow(station)]);
      return right(station);
    } on FuelFailure catch (f) {
      return left(f);
    }
  }

  @override
  Future<DateTime?> lastSyncedAt(String collection) =>
      _local.lastSyncedAt(collection);
}
