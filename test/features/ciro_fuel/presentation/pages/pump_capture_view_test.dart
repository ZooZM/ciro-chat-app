import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/pump_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/pump_capture_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';
import 'dashboard_capture_view_test.dart' show testEvidence;

class _MockPump extends MockCubit<CaptureState> implements PumpCaptureCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockPump cubit;
  setUp(() {
    cubit = _MockPump();
    registerFallbackValue(const Size(1, 1));
    when(() => cubit.start(any())).thenAnswer((_) async {});
    when(() => cubit.rescan()).thenAnswer((_) async {});
    when(() => cubit.submit()).thenAnswer((_) async {});
    when(() => cubit.onAppInactive()).thenAnswer((_) async {});
    when(() => cubit.onAppResumed()).thenAnswer((_) async {});
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  const reading = PumpReading(
    litersMl: 44720,
    litersDecimals: 2,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
  );

  CaptureLocked<PumpReading> locked({Set<PumpWarning> warnings = const {}}) =>
      CaptureLocked<PumpReading>(
        reading: reading,
        evidence: testEvidence,
        carFuelType: FuelType.gasoline95,
        warnings: warnings,
      );

  Future<void> pump(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      PumpCaptureView(
        previewBuilder: (_, __) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<PumpCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: 1.3,
    );
  }

  testWidgets('the three values and the fuel type are read-only text', (
    tester,
  ) async {
    await pump(tester, locked());
    expect(find.text('44.72 L'), findsOneWidget);
    expect(find.textContaining('104.20'), findsWidgets);
    expectNoTextInput(tester);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('each warning shows its text and Continue stays enabled', (
    tester,
  ) async {
    const all = {
      PumpWarning.stationFuelUnsupported,
      PumpWarning.litersOverTank,
      PumpWarning.priceMismatch,
      PumpWarning.totalMismatch,
    };
    await pump(tester, locked(warnings: all));
    const keys = {
      PumpWarning.stationFuelUnsupported: 'fuel.capture.warn_station_fuel',
      PumpWarning.litersOverTank: 'fuel.capture.warn_liters_over_tank',
      PumpWarning.priceMismatch: 'fuel.capture.warn_price_mismatch',
      PumpWarning.totalMismatch: 'fuel.capture.warn_total_mismatch',
    };
    for (final e in keys.entries) {
      expect(find.byKey(ValueKey('warning-${e.key.name}')), findsOneWidget);
      expect(
        find.textContaining(tr(const Locale('en'), e.value)),
        findsOneWidget,
      );
    }
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('continue')),
    );
    expect(button.onPressed, isNotNull);
    // Four warnings at once make the panel scroll.
    await tester.ensureVisible(find.byKey(const ValueKey('continue')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('continue')));
    verify(() => cubit.submit()).called(1);
    expectNoTextInput(tester);
  });

  testWidgets('Arabic renders without overflow', (tester) async {
    await pump(
      tester,
      locked(warnings: {PumpWarning.priceMismatch}),
      locale: const Locale('ar'),
    );
    expectNoOverflow(tester);
    expectDirection(tester, const Locale('ar'));
    expectNoRawFuelKeys(tester);
  });
}
