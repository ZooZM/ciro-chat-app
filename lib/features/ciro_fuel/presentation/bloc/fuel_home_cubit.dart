import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import 'fuel_session_cubit.dart';

/// Fuel home: Start fueling, the "continue your session" banner (FR-056) and
/// the owner's cars (FR-060). The cars come from the cache stream; a refresh
/// only writes the cache (constitution III).
class FuelHomeState extends Equatable {
  const FuelHomeState({
    this.active,
    this.loading = true,
    this.cars = const [],
    this.carsLoaded = false,
    this.carsError,
    this.carsSyncedAt,
  });

  /// The open, unexpired session, or `null`.
  final StartedSession? active;
  final bool loading;

  /// Cars this user owns, from the cache.
  final List<Car> cars;

  /// True once the cache has answered once (an empty list is then "no cars").
  final bool carsLoaded;

  /// Why the last refresh failed. [FuelErrorCode.offline] shows the cache
  /// with "last updated"; anything else shows Retry.
  final FuelErrorCode? carsError;
  final DateTime? carsSyncedAt;

  bool get offline => carsError == FuelErrorCode.offline;

  FuelHomeState copyWith({
    StartedSession? active,
    bool clearActive = false,
    bool? loading,
    List<Car>? cars,
    bool? carsLoaded,
    FuelErrorCode? carsError,
    bool clearCarsError = false,
    DateTime? carsSyncedAt,
  }) => FuelHomeState(
    active: clearActive ? null : (active ?? this.active),
    loading: loading ?? this.loading,
    cars: cars ?? this.cars,
    carsLoaded: carsLoaded ?? this.carsLoaded,
    carsError: clearCarsError ? null : (carsError ?? this.carsError),
    carsSyncedAt: carsSyncedAt ?? this.carsSyncedAt,
  );

  @override
  List<Object?> get props => [
    active,
    loading,
    cars,
    carsLoaded,
    carsError,
    carsSyncedAt,
  ];
}

@injectable
class FuelHomeCubit extends Cubit<FuelHomeState> {
  FuelHomeCubit(this._repository, this._cars) : super(const FuelHomeState());

  final FuelSessionRepository _repository;
  final CarsRepository _cars;
  StreamSubscription<List<Car>>? _carsSub;

  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// The cache first, so the banner and the cars are there at once; then B-13
  /// for a session started on another phone and the cars from the server.
  Future<void> load() async {
    _carsSub ??= _cars.watchOwnedCars().listen((cars) {
      if (!isClosed) emit(state.copyWith(cars: cars, carsLoaded: true));
    });
    final cached = await _repository.cachedActive();
    if (isClosed) return;
    _emitActive(cached, loading: true);
    unawaited(refreshCars());
    await _repository.restoreActive();
    if (isClosed) return;
    _emitActive(await _repository.cachedActive(), loading: false);
  }

  void _emitActive(StartedSession? s, {required bool loading}) {
    final usable = _usable(s);
    emit(
      usable == null
          ? state.copyWith(clearActive: true, loading: loading)
          : state.copyWith(active: usable, loading: loading),
    );
  }

  Future<void> refreshCars() async {
    final result = await _cars.refreshOwnedCars();
    if (isClosed) return;
    final synced = await _cars.lastSyncedAt();
    if (isClosed) return;
    result.fold(
      (f) => emit(
        state.copyWith(carsError: f.code, carsLoaded: true, carsSyncedAt: synced),
      ),
      (_) => emit(
        state.copyWith(
          clearCarsError: true,
          carsLoaded: true,
          carsSyncedAt: synced,
        ),
      ),
    );
  }

  StartedSession? _usable(StartedSession? s) {
    if (s == null || !s.session.isOpen) return null;
    final expires = s.session.updatedAt.add(FuelSessionCubit.sessionTtl);
    return expires.isAfter(now()) ? s : null;
  }

  @override
  Future<void> close() async {
    await _carsSub?.cancel();
    return super.close();
  }
}
