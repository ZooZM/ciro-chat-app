import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/repositories/fuel_transactions_repository.dart';

class FuelTransactionsState extends Equatable {
  const FuelTransactionsState({
    this.history = const TransactionHistory(),
    this.filter = TransactionFilter.none,
    this.loaded = false,
    this.refreshing = false,
    this.error,
    this.syncedAt,
  });

  final TransactionHistory history;
  final TransactionFilter filter;

  /// The cache has answered once.
  final bool loaded;
  final bool refreshing;

  /// Why the last refresh failed. [FuelErrorCode.offline] shows the cache
  /// with "last updated"; anything else shows Retry.
  final FuelErrorCode? error;
  final DateTime? syncedAt;

  List<TransactionItem> get items => history.items;

  /// The owner has no transaction at all.
  bool get isEmpty => loaded && history.totalCount == 0;

  /// There are transactions but none fits the filters.
  bool get noMatch =>
      loaded &&
      history.totalCount > 0 &&
      history.items.isEmpty &&
      !filter.isEmpty;

  bool get offline => error == FuelErrorCode.offline;

  FuelTransactionsState copyWith({
    TransactionHistory? history,
    TransactionFilter? filter,
    bool? loaded,
    bool? refreshing,
    FuelErrorCode? error,
    bool clearError = false,
    DateTime? syncedAt,
  }) => FuelTransactionsState(
    history: history ?? this.history,
    filter: filter ?? this.filter,
    loaded: loaded ?? this.loaded,
    refreshing: refreshing ?? this.refreshing,
    error: clearError ? null : (error ?? this.error),
    syncedAt: syncedAt ?? this.syncedAt,
  );

  @override
  List<Object?> get props => [
    history,
    filter,
    loaded,
    refreshing,
    error,
    syncedAt,
  ];
}

/// The owner's history (FR-080). The screen follows the cache; a refresh
/// only writes it (constitution III). Filters are applied on the phone.
@injectable
class FuelTransactionsCubit extends Cubit<FuelTransactionsState> {
  FuelTransactionsCubit(this._repository)
    : super(const FuelTransactionsState());

  final FuelTransactionsRepository _repository;
  StreamSubscription<TransactionHistory>? _sub;

  /// [carId] starts the screen filtered to one car (from car detail).
  Future<void> open({String? carId}) async {
    _listen(TransactionFilter(carId: carId));
    await refresh();
  }

  void _listen(TransactionFilter filter) {
    emit(state.copyWith(filter: filter));
    _sub?.cancel();
    _sub = _repository.watchHistory(filter).listen((h) {
      if (!isClosed) emit(state.copyWith(history: h, loaded: true));
    });
  }

  Future<void> refresh() async {
    if (state.refreshing) return;
    emit(state.copyWith(refreshing: true));
    final result = await _repository.refresh();
    if (isClosed) return;
    final synced = await _repository.lastSyncedAt();
    if (isClosed) return;
    result.fold(
      (f) => emit(
        state.copyWith(
          refreshing: false,
          error: f.code,
          loaded: true,
          syncedAt: synced,
        ),
      ),
      (_) => emit(
        state.copyWith(
          refreshing: false,
          clearError: true,
          loaded: true,
          syncedAt: synced,
        ),
      ),
    );
  }

  void setCar(String? carId) => _listen(
    carId == null
        ? state.filter.copyWith(clearCar: true)
        : state.filter.copyWith(carId: carId),
  );

  void setDriver(String? driverId) => _listen(
    driverId == null
        ? state.filter.copyWith(clearDriver: true)
        : state.filter.copyWith(driverId: driverId),
  );

  void setMonth(DateTime? month) => _listen(
    month == null
        ? state.filter.copyWith(clearMonth: true)
        : state.filter.copyWith(month: month),
  );

  /// Adds the [group] of statuses to the filter, or removes it when every
  /// status of the group is already there ("Waiting" is pending + processing).
  void toggleStatuses(Set<PaymentStatus> group) {
    final now = state.filter.statuses;
    final next = now.containsAll(group)
        ? now.difference(group)
        : {...now, ...group};
    _listen(state.filter.copyWith(statuses: next));
  }

  void clearAll() => _listen(TransactionFilter.none);

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
