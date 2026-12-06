import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_result_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/fuel_result_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockResult extends MockCubit<FuelResultState>
    implements FuelResultCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockResult cubit;
  setUp(() {
    cubit = _MockResult();
    when(() => cubit.close()).thenAnswer((_) async {});
  });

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
    fuelType: FuelType.gasoline95,
    litersMl: 44720,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
    publishedPriceMilli: 2180,
    calculatedTotalHalalas: 9749,
    carFuelTypeSnapshot: FuelType.gasoline91,
    carTankCapacityMlSnapshot: 40000,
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

  Future<void> pump(
    WidgetTester tester,
    FuelSession s, {
    Locale locale = const Locale('en'),
    bool offline = false,
    VoidCallback? onStartAgain,
  }) async {
    stub(
      cubit,
      FuelResultState(
        started: StartedSession(session: s),
        offline: offline,
      ),
    );
    await pumpUi(
      tester,
      Scaffold(
        body: FuelResultView(
          onStartAgain: onStartAgain ?? () {},
          onHome: () {},
        ),
      ),
      providers: [BlocProvider<FuelResultCubit>.value(value: cubit)],
      locale: locale,
      textScale: 1.3,
    );
  }

  for (final locale in kLocales) {
    group(locale.languageCode, () {
      for (final status in PaymentStatus.values) {
        testWidgets('accepted, payment $status shows its own label', (
          tester,
        ) async {
          await pump(
            tester,
            session(SessionStatus.accepted, payment: status),
            locale: locale,
          );
          expect(
            find.text(tr(locale, 'fuel.payment_status.${status.name}')),
            findsOneWidget,
          );
          // "Paid" is for completed only (FR-051).
          final paid = tr(locale, 'fuel.payment_status.completed');
          expect(
            find.text(paid),
            status == PaymentStatus.completed ? findsOneWidget : findsNothing,
          );
          // "Paid from the owner's wallet" is not said of a payment that failed.
          final failed =
              status == PaymentStatus.failed ||
              status == PaymentStatus.canceled;
          expect(
            find.text(tr(locale, 'fuel.result.accepted_paid_from')),
            failed ? findsNothing : findsOneWidget,
          );
          expectNoRawFuelKeys(tester);
          expectNoOverflow(tester);
        });
      }

      testWidgets('accepted shows liters at the server display rule', (
        tester,
      ) async {
        await pump(
          tester,
          session(SessionStatus.accepted, payment: PaymentStatus.pending),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('result-liters')), findsOneWidget);
        expect(find.textContaining('44.72'), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsNothing);
      });

      testWidgets('rejected lists all five reasons with their values', (
        tester,
      ) async {
        await pump(
          tester,
          session(SessionStatus.rejected, rejections: RejectionReason.values),
          locale: locale,
        );
        for (final r in RejectionReason.values) {
          expect(find.byKey(ValueKey('reason-${r.name}')), findsOneWidget);
        }
        expect(find.byKey(const ValueKey('no-payment')), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsOneWidget);
        // The values the server returned are filled in.
        expect(find.textContaining('44.72'), findsWidgets);
        expect(find.textContaining('40'), findsWidgets);
        expect(find.textContaining('2.330'), findsNothing);
        expect(find.textContaining('2.33'), findsWidgets);
        expect(find.textContaining('2.18'), findsWidgets);
        expectNoRawFuelKeys(tester);
        expect(
          find.textContaining('{'),
          findsNothing,
          reason: 'a placeholder was left unfilled',
        );
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      testWidgets('payment failed with insufficient balance says so', (
        tester,
      ) async {
        await pump(
          tester,
          session(
            SessionStatus.accepted,
            payment: PaymentStatus.failed,
            reason: PaymentFailureReason.insufficientBalance,
          ),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('wallet-empty')), findsOneWidget);
        expect(find.byKey(const ValueKey('no-payment')), findsOneWidget);
        expect(find.byKey(const ValueKey('start-again')), findsOneWidget);
        expect(
          find.text(tr(locale, 'fuel.payment_status.completed')),
          findsNothing,
        );
        expectNoOverflow(tester);
      });

      testWidgets('payment failed for another reason has no wallet line', (
        tester,
      ) async {
        await pump(
          tester,
          session(
            SessionStatus.accepted,
            payment: PaymentStatus.failed,
            reason: PaymentFailureReason.transferError,
          ),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('wallet-empty')), findsNothing);
        expect(find.byKey(const ValueKey('start-again')), findsOneWidget);
      });
    });
  }

  testWidgets('no transaction yet → no "Paid", just the decision', (
    tester,
  ) async {
    await pump(tester, session(SessionStatus.accepted));
    expect(find.byKey(const ValueKey('payment-unknown')), findsOneWidget);
    expect(
      find.text(tr(const Locale('en'), 'fuel.payment_status.completed')),
      findsNothing,
    );
  });

  testWidgets('Start again calls back, and offline is noted', (tester) async {
    var n = 0;
    await pump(
      tester,
      session(
        SessionStatus.rejected,
        rejections: [RejectionReason.totalMismatch],
      ),
      offline: true,
      onStartAgain: () => n++,
    );
    expect(find.byKey(const ValueKey('result-offline')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('start-again')));
    await tester.tap(find.byKey(const ValueKey('start-again')));
    expect(n, 1);
  });

  testWidgets('the poll schedule never leaves a gap above 8 s (SC-009)', (
    tester,
  ) async {
    final c = FuelResultCubit(_NoRepo());
    expect(c.pollDelays.every((d) => d <= const Duration(seconds: 8)), isTrue);
    await c.close();
  });
}

class _NoRepo extends Mock implements FuelSessionRepository {}
