import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_session.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import 'fuel_session_cubit.dart';

/// Fuel home (the US1 part): Start fueling, and a "continue your session"
/// banner while a session is open on this phone (FR-056).
class FuelHomeState extends Equatable {
  const FuelHomeState({this.active, this.loading = true});

  /// The open, unexpired session, or `null`.
  final StartedSession? active;
  final bool loading;

  @override
  List<Object?> get props => [active, loading];
}

@injectable
class FuelHomeCubit extends Cubit<FuelHomeState> {
  FuelHomeCubit(this._repository) : super(const FuelHomeState());

  final FuelSessionRepository _repository;

  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// The cache first, so the banner is there at once; then B-13 for a session
  /// started on another phone; then the cache again (it is the source).
  Future<void> load() async {
    final cached = await _repository.cachedActive();
    if (isClosed) return;
    emit(FuelHomeState(active: _usable(cached), loading: true));
    await _repository.restoreActive();
    if (isClosed) return;
    final after = await _repository.cachedActive();
    if (isClosed) return;
    emit(FuelHomeState(active: _usable(after), loading: false));
  }

  StartedSession? _usable(StartedSession? s) {
    if (s == null || !s.session.isOpen) return null;
    final expires = s.session.updatedAt.add(FuelSessionCubit.sessionTtl);
    return expires.isAfter(now()) ? s : null;
  }
}
