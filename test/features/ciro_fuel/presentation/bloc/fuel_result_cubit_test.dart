import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_result_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements FuelSessionRepository {}

void main() {
  late _Repo repo;
  late StreamController<StartedSession?> stream;

  FuelSession session(
    SessionStatus status, {
    PaymentStatus? payment,
    PaymentFailureReason? reason,
    List<RejectionReason> rejections = const [],
  }) => FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: status,
    litersMl: 44720,
    totalHalalas: 10420,
    rejectionReasons: rejections,
    payment: payment == null
        ? null
        : SessionPaymentRef(
            transactionId: 't1',
            status: payment,
            failureReason: reason,
            amountHalalas: 10420,
          ),
    createdAt: DateTime.utc(2026, 5, 1, 8),
    updatedAt: DateTime.utc(2026, 5, 1, 8, 5),
  );

  StartedSession started(
    SessionStatus s, {
    PaymentStatus? payment,
    PaymentFailureReason? reason,
    List<RejectionReason> rejections = const [],
  }) => StartedSession(
    session: session(
      s,
      payment: payment,
      reason: reason,
      rejections: rejections,
    ),
  );

  late FuelSession refreshed;
  var refreshCalls = 0;
  var refreshOffline = false;

  setUp(() {
    repo = _Repo();
    refreshCalls = 0;
    refreshOffline = false;
    refreshed = session(SessionStatus.accepted, payment: PaymentStatus.pending);
    stream = StreamController<StartedSession?>.broadcast();
    when(() => repo.watchSession('v1')).thenAnswer((_) => stream.stream);
    when(() => repo.refreshSession('v1')).thenAnswer((_) async {
      refreshCalls++;
      return refreshOffline
          ? left(const FuelFailure(FuelErrorCode.offline))
          : right(refreshed);
    });
    when(() => repo.releaseSession('v1')).thenAnswer((_) async {});
  });
  tearDown(() => stream.close());

  Future<FuelResultCubit> open() async {
    final c = FuelResultCubit(repo)
      ..pollDelays = const [Duration(milliseconds: 30)];
    await c.open('v1');
    return c;
  }

  Future<void> wait([int ms = 120]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  test(
    'the status shown comes from watchSession, not from a refresh',
    () async {
      final c = await open();
      expect(
        c.state.session,
        isNull,
        reason: 'a refresh result is not emitted',
      );
      stream.add(
        started(SessionStatus.accepted, payment: PaymentStatus.pending),
      );
      await pumpEventQueue();
      expect(c.state.paymentStatus, PaymentStatus.pending);
      await c.close();
    },
  );

  test('accepted polls refreshSession until completed, then stops', () async {
    final c = await open();
    stream.add(started(SessionStatus.accepted, payment: PaymentStatus.pending));
    await wait(100);
    expect(refreshCalls, greaterThan(2), reason: 'it keeps polling');
    stream.add(
      started(SessionStatus.accepted, payment: PaymentStatus.completed),
    );
    await pumpEventQueue();
    await wait(60);
    final after = refreshCalls;
    await wait(150);
    expect(refreshCalls, after, reason: 'no poll once completed');
    expect(c.state.waitingForPayment, isFalse);
    await c.close();
  });

  test('failed and canceled are terminal too', () async {
    for (final s in [PaymentStatus.failed, PaymentStatus.canceled]) {
      refreshCalls = 0;
      final c = await open();
      stream.add(started(SessionStatus.accepted, payment: s));
      await pumpEventQueue();
      final after = refreshCalls;
      await wait(120);
      expect(refreshCalls, after, reason: '$s');
      expect(c.state.paymentFailed, isTrue);
      await c.close();
    }
  });

  test('a lower status than the one held is ignored', () async {
    final c = await open();
    stream.add(
      started(SessionStatus.accepted, payment: PaymentStatus.processing),
    );
    await pumpEventQueue();
    stream.add(started(SessionStatus.accepted, payment: PaymentStatus.pending));
    await pumpEventQueue();
    expect(c.state.paymentStatus, PaymentStatus.processing);
    stream.add(
      started(SessionStatus.accepted, payment: PaymentStatus.completed),
    );
    await pumpEventQueue();
    expect(c.state.paymentStatus, PaymentStatus.completed);
    await c.close();
  });

  test(
    'offline keeps showing the last cached status and is marked offline',
    () async {
      final c = await open();
      stream.add(
        started(SessionStatus.accepted, payment: PaymentStatus.processing),
      );
      await pumpEventQueue();
      refreshOffline = true;
      await wait(100);
      expect(c.state.offline, isTrue);
      expect(c.state.paymentStatus, PaymentStatus.processing);
      refreshOffline = false;
      await wait(100);
      expect(c.state.offline, isFalse);
      await c.close();
    },
  );

  test(
    'polling pauses in the background and polls once at once on resume',
    () async {
      final c = await open();
      stream.add(
        started(SessionStatus.accepted, payment: PaymentStatus.pending),
      );
      await pumpEventQueue();
      c.onAppPaused();
      await wait(60);
      final paused = refreshCalls;
      await wait(150);
      expect(refreshCalls, paused, reason: 'no polls in the background');
      c.onAppResumed();
      await pumpEventQueue();
      expect(refreshCalls, paused + 1, reason: 'one poll right away');
      await c.close();
    },
  );

  test(
    'accepted with no payment found yet keeps polling for it (API.md §10)',
    () async {
      refreshed = session(SessionStatus.accepted);
      final c = await open();
      stream.add(started(SessionStatus.accepted));
      await pumpEventQueue();
      final after = refreshCalls;
      await wait(150);
      expect(refreshCalls, greaterThan(after));
      expect(c.state.isAccepted, isTrue);
      expect(c.state.waitingForPayment, isTrue);
      verifyNever(() => repo.releaseSession('v1'));
      await c.close();
    },
  );

  test(
    'manual-review-pending waits for the owner: polls, keeps the session',
    () async {
      refreshed = session(SessionStatus.manualReviewPending);
      final c = await open();
      stream.add(started(SessionStatus.manualReviewPending));
      await pumpEventQueue();
      final after = refreshCalls;
      await wait(150);
      expect(refreshCalls, greaterThan(after));
      expect(c.state.awaitingOwner, isTrue);
      expect(c.state.waiting, isTrue);
      verifyNever(() => repo.releaseSession('v1'));
      // The owner decides: the poller stops.
      stream.add(started(SessionStatus.rejected));
      await pumpEventQueue();
      final decided = refreshCalls;
      await wait(150);
      expect(refreshCalls, decided);
      expect(c.state.isRejected, isTrue);
      await c.close();
    },
  );

  test(
    'rejected shows the reasons, does not poll, and releases the session',
    () async {
      refreshed = session(SessionStatus.rejected);
      final c = await open();
      stream.add(
        started(
          SessionStatus.rejected,
          rejections: [
            RejectionReason.unitPriceMismatch,
            RejectionReason.totalMismatch,
          ],
        ),
      );
      await pumpEventQueue();
      final after = refreshCalls;
      await wait(150);
      expect(refreshCalls, after);
      expect(c.state.isRejected, isTrue);
      expect(c.state.session!.rejectionReasons, hasLength(2));
      verify(() => repo.releaseSession('v1')).called(1);
      await c.close();
      verifyNever(() => repo.releaseSession('v1'));
    },
  );

  test('a failed payment is paymentFailed, whatever the reason', () async {
    for (final reason in [null, ...PaymentFailureReason.values]) {
      final c = await open();
      stream.add(
        started(
          SessionStatus.accepted,
          payment: PaymentStatus.failed,
          reason: reason,
        ),
      );
      await pumpEventQueue();
      expect(c.state.paymentFailed, isTrue, reason: '$reason');
      expect(c.state.waiting, isFalse);
      await c.close();
    }
  });

  test('a terminal payment releases the active session', () async {
    final c = await open();
    stream.add(
      started(SessionStatus.accepted, payment: PaymentStatus.completed),
    );
    await pumpEventQueue();
    verify(() => repo.releaseSession('v1')).called(1);
    await c.close();
  });

  test(
    'close() stops the poller and releases a final session left unpaid',
    () async {
      final c = await open();
      stream.add(
        started(SessionStatus.accepted, payment: PaymentStatus.pending),
      );
      await pumpEventQueue();
      await c.close();
      final after = refreshCalls;
      await wait(150);
      expect(refreshCalls, after);
      verify(() => repo.releaseSession('v1')).called(1);
    },
  );
}
