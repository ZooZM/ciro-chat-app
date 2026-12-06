import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/drivers_repository.dart';

class InvitationsState extends Equatable {
  const InvitationsState({
    this.received = const [],
    this.loaded = false,
    this.busyId,
    this.error,
    this.refreshError,
  });

  /// Invitations sent to me, newest first, from the cache.
  final List<DriverInvitation> received;
  final bool loaded;

  /// The invitation being answered right now.
  final String? busyId;

  /// Why the last answer failed.
  final FuelErrorCode? error;

  /// Why the last refresh failed.
  final FuelErrorCode? refreshError;

  List<DriverInvitation> get pending =>
      received.where((i) => i.status == InvitationStatus.sent).toList();

  List<DriverInvitation> get answered =>
      received.where((i) => i.status != InvitationStatus.sent).toList();

  InvitationsState copyWith({
    List<DriverInvitation>? received,
    bool? loaded,
    String? busyId,
    bool clearBusy = false,
    FuelErrorCode? error,
    bool clearError = false,
    FuelErrorCode? refreshError,
    bool clearRefreshError = false,
  }) => InvitationsState(
    received: received ?? this.received,
    loaded: loaded ?? this.loaded,
    busyId: clearBusy ? null : (busyId ?? this.busyId),
    error: clearError ? null : (error ?? this.error),
    refreshError: clearRefreshError
        ? null
        : (refreshError ?? this.refreshError),
  );

  @override
  List<Object?> get props => [received, loaded, busyId, error, refreshError];
}

/// The invitations sent to me (FR-072). The screen follows the cache; an
/// answer goes to the server first.
@injectable
class InvitationsCubit extends Cubit<InvitationsState> {
  InvitationsCubit(this._drivers) : super(const InvitationsState());

  final DriversRepository _drivers;
  StreamSubscription<List<DriverInvitation>>? _sub;

  Future<void> open() async {
    _sub ??= _drivers.watchReceived().listen((list) {
      if (!isClosed) emit(state.copyWith(received: list, loaded: true));
    });
    await refresh();
  }

  Future<void> refresh() async {
    final result = await _drivers.refreshInvitations();
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(refreshError: f.code, loaded: true)),
      (_) => emit(state.copyWith(clearRefreshError: true, loaded: true)),
    );
  }

  Future<void> accept(String id) => _answer(id, _drivers.accept);

  Future<void> reject(String id) => _answer(id, _drivers.reject);

  Future<void> _answer(
    String id,
    Future<Either<FuelFailure, Unit>> Function(String) call,
  ) async {
    if (state.busyId != null) return;
    emit(state.copyWith(busyId: id, clearError: true));
    final result = await call(id);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(clearBusy: true, error: f.code)),
      (_) => emit(state.copyWith(clearBusy: true)),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
