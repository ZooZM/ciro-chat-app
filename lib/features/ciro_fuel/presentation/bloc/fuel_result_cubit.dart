import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/utils/backoff_poller.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/rules/payment_status_order.dart';

/// The result screen: the server's decision and, for an accepted session, the
/// payment status (FR-050 to FR-055).
class FuelResultState extends Equatable {
  const FuelResultState({this.started, this.offline = false});

  final StartedSession? started;

  /// The last poll could not reach the server; the status shown is the last
  /// cached one.
  final bool offline;

  FuelSession? get session => started?.session;
  SessionPaymentRef? get payment => session?.payment;
  PaymentStatus? get paymentStatus => payment?.status;

  bool get isRejected => session?.status == SessionStatus.rejected;
  bool get isAccepted => session?.status == SessionStatus.accepted;

  /// Manual verification: the car owner has not decided yet (API.md §9.3).
  bool get awaitingOwner => session?.awaitingOwner ?? false;

  /// Accepted and the payment failed or was canceled: same advice as a
  /// rejection (FR-052).
  bool get paymentFailed =>
      isAccepted &&
      (paymentStatus == PaymentStatus.failed ||
          paymentStatus == PaymentStatus.canceled);

  /// Accepted, with a payment that is not found yet or has not reached a
  /// final status. The payment is the session's transaction (API.md §10).
  bool get waitingForPayment =>
      isAccepted && (payment == null || !payment!.status.isTerminal);

  /// Something will still change: keep polling.
  bool get waiting => waitingForPayment || awaitingOwner;

  @override
  List<Object?> get props => [started, offline];
}

@injectable
class FuelResultCubit extends Cubit<FuelResultState> {
  FuelResultCubit(this._repository) : super(const FuelResultState());

  final FuelSessionRepository _repository;

  /// The poll schedule; SC-009 needs no gap above 8 s.
  @visibleForTesting
  List<Duration> pollDelays = BackoffPoller.defaultDelays;

  StreamSubscription<StartedSession?>? _sub;
  BackoffPoller? _poller;
  String? _id;
  PaymentStatus? _held;
  bool _released = false;
  bool _paused = false;

  Future<void> open(String id) async {
    _id = id;
    await _sub?.cancel();
    _sub = _repository.watchSession(id).listen(_onSession);
    _poller?.dispose();
    _poller = BackoffPoller(poll: _poll, delays: pollDelays);
    await _refresh();
    _syncPoller();
  }

  /// Polls pause while the app is in the background.
  void onAppPaused() {
    _paused = true;
    _poller?.pause();
  }

  /// One poll at once on resume, then the schedule goes on.
  void onAppResumed() {
    _paused = false;
    _poller?.resume();
  }

  /// Leaving the result screen forgets the session on this phone.
  Future<void> release() => _release();

  Future<bool> _poll() async {
    await _refresh();
    return !state.waiting;
  }

  /// Only writes the cache: the screen follows [watchSession] (constitution
  /// III). A failure just marks the screen offline.
  Future<void> _refresh() async {
    final id = _id;
    if (id == null) return;
    final result = await _repository.refreshSession(id);
    if (isClosed) return;
    final offline = result.isLeft();
    if (offline != state.offline) {
      emit(FuelResultState(started: state.started, offline: offline));
    }
  }

  void _onSession(StartedSession? started) {
    if (isClosed || started == null) return;
    final incoming = started.session.payment?.status;
    final held = _held;
    // Statuses only move forward: a lower one is a stale read.
    if (incoming != null &&
        held != null &&
        !canReplacePaymentStatus(held, incoming)) {
      return;
    }
    if (incoming != null) _held = incoming;
    emit(FuelResultState(started: started, offline: state.offline));
    if (state.isRejected || (incoming != null && incoming.isTerminal)) {
      unawaited(_release());
    }
    _syncPoller();
  }

  void _syncPoller() {
    final poller = _poller;
    if (poller == null) return;
    if (state.waiting) {
      if (!poller.isRunning && !_paused) poller.start();
    } else {
      poller.stop();
    }
  }

  Future<void> _release() async {
    final id = _id;
    if (id == null || _released) return;
    _released = true;
    await _repository.releaseSession(id);
  }

  @override
  Future<void> close() async {
    _poller?.dispose();
    await _sub?.cancel();
    if (state.session?.isFinal ?? false) await _release();
    return super.close();
  }
}
