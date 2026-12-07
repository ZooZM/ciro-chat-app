import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/repositories/fuel_session_repository.dart';

/// Which screen the session host shows (data-model §5.1).
enum SessionPhase {
  loading,
  dashboardBefore,
  fuelToAsk,
  pump,
  dashboardAfter,
  finishing,
  result,
  expired,

  /// The server no longer knows the session (404): go back to Fuel home.
  gone,

  /// Offline with nothing cached: nothing to show yet.
  unavailable,
}

class FuelSessionState extends Equatable {
  const FuelSessionState({
    this.phase = SessionPhase.loading,
    this.started,
    this.offline = false,
    this.doneSteps = const {},
    this.expiresAt,
    this.error,
    this.completing = false,
    this.canceling = false,
  });

  final SessionPhase phase;
  final StartedSession? started;

  /// The refresh failed for lack of a connection: the cached step is shown.
  final bool offline;

  /// Steps the server has accepted (the progress bar).
  final Set<CaptureStep> doneSteps;

  /// `updatedAt + 30 min`. Advisory: the server decides (FR-055).
  final DateTime? expiresAt;
  final FuelErrorCode? error;

  /// `complete` is in flight (the finishing screen).
  final bool completing;

  /// B-14 `cancel` is in flight.
  final bool canceling;

  FuelSession? get session => started?.session;

  /// Advisory time left; never negative.
  Duration timeLeft(DateTime now) {
    final end = expiresAt;
    if (end == null) return Duration.zero;
    final d = end.difference(now);
    return d.isNegative ? Duration.zero : d;
  }

  FuelSessionState copyWith({
    SessionPhase? phase,
    StartedSession? started,
    bool? offline,
    Set<CaptureStep>? doneSteps,
    DateTime? expiresAt,
    FuelErrorCode? error,
    bool clearError = false,
    bool? completing,
    bool? canceling,
  }) => FuelSessionState(
    phase: phase ?? this.phase,
    started: started ?? this.started,
    offline: offline ?? this.offline,
    doneSteps: doneSteps ?? this.doneSteps,
    expiresAt: expiresAt ?? this.expiresAt,
    error: clearError ? null : (error ?? this.error),
    completing: completing ?? this.completing,
    canceling: canceling ?? this.canceling,
  );

  @override
  List<Object?> get props => [
    phase,
    started,
    offline,
    doneSteps,
    expiresAt,
    error,
    completing,
    canceling,
  ];
}

/// Follows one session. State comes from `watchSession(id)`; the refresh only
/// triggers a cache write (constitution III) and its failures decide the
/// expired / gone / offline phases.
@injectable
class FuelSessionCubit extends Cubit<FuelSessionState> {
  FuelSessionCubit(this._repository) : super(const FuelSessionState());

  static const sessionTtl = Duration(minutes: 30);

  final FuelSessionRepository _repository;
  StreamSubscription<StartedSession?>? _sub;
  String? _id;
  bool _fuelToAskSeen = false;

  Future<void> open(String id) async {
    _id = id;
    await _sub?.cancel();
    _sub = _repository.watchSession(id).listen(_onSession);
    await reload();
  }

  /// Asks the server for the session again (after a 409, on resume, or when
  /// the driver comes back online).
  Future<void> reload() async {
    final id = _id;
    if (id == null) return;
    final result = await _repository.refreshSession(id);
    if (isClosed) return;
    result.match(_onFailure, (_) {
      if (state.offline || state.error != null) {
        emit(state.copyWith(offline: false, clearError: true));
      }
    });
  }

  /// The after step is in and only `complete` is left: runs on entering the
  /// finishing screen, and again from **Finish** after a failure (FR-047).
  Future<void> complete() async {
    final id = _id;
    if (id == null || state.completing) return;
    emit(state.copyWith(completing: true, clearError: true));
    final result = await _repository.complete(id);
    if (isClosed) return;
    emit(state.copyWith(completing: false));
    result.match(_onFailure, (_) {});
  }

  /// Gives the session up on this phone: `true` once the remembered session
  /// is gone; `false` shows the error. The server has no cancel route, so
  /// the session expires there by itself (API.md §9.1).
  Future<bool> cancel() async {
    final id = _id;
    if (id == null || state.canceling) return false;
    emit(state.copyWith(canceling: true, clearError: true));
    final result = await _repository.cancel(id);
    if (isClosed) return false;
    return result.match(
      (f) {
        emit(state.copyWith(canceling: false, error: f.code));
        return false;
      },
      (_) {
        emit(state.copyWith(canceling: false, phase: SessionPhase.gone));
        return true;
      },
    );
  }

  /// "Fuel to ask for" → the pump camera.
  void continueToPump() {
    _fuelToAskSeen = true;
    final s = state.started;
    if (s != null) _emitFor(s);
  }

  /// The result screen is done: forget the session on this phone.
  Future<void> release() async {
    final id = _id;
    if (id != null) await _repository.releaseSession(id);
  }

  void _onSession(StartedSession? started) {
    if (isClosed || started == null)
      return; // a clear is explained by _onFailure
    _emitFor(started);
  }

  void _emitFor(StartedSession started) {
    final s = started.session;
    emit(
      FuelSessionState(
        phase: _phaseFor(s),
        started: started,
        offline: state.offline,
        doneSteps: _done(s),
        expiresAt: s.updatedAt.add(sessionTtl),
        error: state.error,
        completing: state.completing,
        canceling: state.canceling,
      ),
    );
  }

  SessionPhase _phaseFor(FuelSession s) => switch (s.status) {
    SessionStatus.tagScanned => SessionPhase.dashboardBefore,
    SessionStatus.dashboardBeforeDone =>
      _fuelToAskSeen ? SessionPhase.pump : SessionPhase.fuelToAsk,
    SessionStatus.pumpDone => SessionPhase.dashboardAfter,
    SessionStatus.dashboardAfterDone => SessionPhase.finishing,
    // The result screen waits for the car owner's decision (API.md §9.3).
    SessionStatus.manualReviewPending ||
    SessionStatus.accepted ||
    SessionStatus.rejected => SessionPhase.result,
    SessionStatus.expired || SessionStatus.canceled => SessionPhase.expired,
  };

  Set<CaptureStep> _done(FuelSession s) => switch (s.status) {
    SessionStatus.tagScanned ||
    SessionStatus.expired ||
    SessionStatus.canceled => {},
    SessionStatus.dashboardBeforeDone => {CaptureStep.dashboardBefore},
    SessionStatus.pumpDone => {CaptureStep.dashboardBefore, CaptureStep.pump},
    SessionStatus.dashboardAfterDone ||
    SessionStatus.manualReviewPending ||
    SessionStatus.accepted ||
    SessionStatus.rejected => CaptureStep.values.toSet(),
  };

  void _onFailure(FuelFailure f) {
    debugPrint(
      '[FuelSession] ${_id} failed: ${f.code} ${f.statusCode} ${f.message}',
    );
    switch (f.code) {
      case FuelErrorCode.sessionExpired:
        emit(state.copyWith(phase: SessionPhase.expired, clearError: true));
      case FuelErrorCode.notFound:
        emit(state.copyWith(phase: SessionPhase.gone, clearError: true));
      case FuelErrorCode.offline:
        emit(
          state.started == null
              ? state.copyWith(phase: SessionPhase.unavailable, offline: true)
              : state.copyWith(offline: true),
        );
      default:
        emit(state.copyWith(error: f.code));
    }
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
