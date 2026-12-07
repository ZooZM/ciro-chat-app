import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_to_ask_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/fuel_to_ask_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockAsk extends MockCubit<FuelToAskState> implements FuelToAskCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockAsk cubit;
  setUp(() {
    cubit = _MockAsk();
    when(() => cubit.load(any())).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelToAskState state, {
    Locale locale = const Locale('en'),
    VoidCallback? onContinue,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      Scaffold(
        body: FuelToAskView(
          fuelType: FuelType.gasoline95,
          onContinue: onContinue ?? () {},
        ),
      ),
      providers: [BlocProvider<FuelToAskCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
    );
  }

  final ready = FuelToAskReady(
    priceMilli: 2330,
    updatedAt: DateTime.utc(2026, 5, 1, 9),
  );

  for (final locale in kLocales) {
    testWidgets('fuel type and price show (${locale.languageCode})', (
      tester,
    ) async {
      await pump(tester, ready, locale: locale);
      expect(find.byKey(const ValueKey('ask-title')), findsOneWidget);
      // 2.33 SAR with two decimals (digits may be Arabic-Indic in ar).
      final shown = find.byWidgetPredicate(
        (w) =>
            w is RichText &&
            (w.text.toPlainText().contains('2.33') ||
                w.text.toPlainText().contains('٢٫٣٣') ||
                w.text.toPlainText().contains('٢.٣٣')),
      );
      expect(shown, findsWidgets);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('Continue opens the pump camera', (tester) async {
    var n = 0;
    await pump(tester, ready, onContinue: () => n++);
    // At 2x text the page scrolls; the button sits at its foot.
    await tester.ensureVisible(find.byKey(const ValueKey('continue')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('continue')));
    expect(n, 1);
  });

  testWidgets('prices unavailable → an error with Retry', (tester) async {
    await pump(tester, const FuelToAskError(FuelErrorCode.pricesUnavailable));
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.pricesUnavailable')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('retry-price')));
    verify(() => cubit.load(FuelType.gasoline95)).called(1);
  });
}
