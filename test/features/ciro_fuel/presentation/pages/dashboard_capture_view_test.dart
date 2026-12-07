import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/capture_state.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/dashboard_capture_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/dashboard_capture_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class MockDashboardCubit extends MockCubit<CaptureState>
    implements DashboardCaptureCubit {}

final testEvidence = EvidencePhoto(
  filePath: '/nonexistent.jpg',
  ocrRaw: '',
  capturedAt: DateTime(2026, 1, 1),
);

MockDashboardCubit newDashboardCubit() {
  final cubit = MockDashboardCubit();
  registerFallbackValue(const Size(1, 1));
  registerFallbackValue(GaugePosition.half);
  when(() => cubit.start(any())).thenAnswer((_) async {});
  when(() => cubit.rescan()).thenAnswer((_) async {});
  when(() => cubit.submit()).thenAnswer((_) async {});
  when(() => cubit.retry()).thenAnswer((_) async {});
  when(() => cubit.onAppInactive()).thenAnswer((_) async {});
  when(() => cubit.onAppResumed()).thenAnswer((_) async {});
  when(() => cubit.toggleTorch()).thenAnswer((_) async {});
  when(() => cubit.pickGauge(any())).thenReturn(null);
  when(() => cubit.close()).thenAnswer((_) async {});
  return cubit;
}

void main() {
  setUpAll(initUiTests);

  late MockDashboardCubit cubit;
  setUp(() => cubit = newDashboardCubit());

  Future<void> pump(
    WidgetTester tester,
    CaptureState state, {
    Locale locale = const Locale('en'),
    double scale = 1,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      DashboardCaptureView(
        mode: DashboardCaptureMode.before,
        capacityMl: 60000,
        previewBuilder: (_, __) => const ColoredBox(color: Colors.black12),
      ),
      providers: [BlocProvider<DashboardCaptureCubit>.value(value: cubit)],
      locale: locale,
      textScale: scale,
    );
  }

  // Step 1 asks for the tank gauge (API.md sends it with step 3), so the
  // usual locked state already has one picked.
  CaptureLocked<DashboardReading> locked({
    SubmitState submit = const SubmitIdle(),
    GaugePosition? gauge = GaugePosition.half,
  }) => CaptureLocked<DashboardReading>(
    reading: const DashboardReading(odometerKm: 84210, dteKm: 420),
    evidence: testEvidence,
    gauge: gauge,
    submit: submit,
  );

  testWidgets('scanning shows the odometer and D.T.E. chips', (tester) async {
    await pump(tester, const CaptureScanning());
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.field_odometer')),
      findsWidgets,
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.field_dte')),
      findsWidgets,
    );
    expectNoRawFuelKeys(tester);
    expectNoTextInput(tester);
  });

  for (final locale in kLocales) {
    testWidgets(
      'locked shows read-only values with Rescan and Continue (${locale.languageCode})',
      (tester) async {
        await pump(tester, locked(), locale: locale, scale: 2);
        expect(find.textContaining('84'), findsWidgets);
        expect(find.byKey(const ValueKey('rescan')), findsOneWidget);
        expect(find.byKey(const ValueKey('continue')), findsOneWidget);
        expectNoTextInput(tester);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        // At 200 % the gauge row pushes the buttons below the fold.
        await tester.ensureVisible(find.byKey(const ValueKey('continue')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('continue')));
        verify(() => cubit.submit()).called(1);
        await tester.ensureVisible(find.byKey(const ValueKey('rescan')));
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('rescan')));
        verify(() => cubit.rescan()).called(1);
      },
    );
  }

  testWidgets('step 1 asks for the gauge and Continue waits for a pick', (
    tester,
  ) async {
    await pump(tester, locked(gauge: null));
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.gauge_title')),
      findsOneWidget,
    );
    for (final p in GaugePosition.values) {
      expect(find.byKey(ValueKey('gauge-${p.name}')), findsOneWidget);
    }
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('continue')),
    );
    expect(button.onPressed, isNull);
    await tester.ensureVisible(find.byKey(const ValueKey('gauge-quarter')));
    await tester.tap(find.byKey(const ValueKey('gauge-quarter')));
    verify(() => cubit.pickGauge(GaugePosition.quarter)).called(1);
  });

  testWidgets('a picked gauge shows the litres in a 60 L tank', (tester) async {
    await pump(tester, locked(gauge: GaugePosition.threeQuarters));
    expect(find.textContaining('45.000'), findsOneWidget);
  });

  testWidgets(
    'an offline send says it needs a connection and keeps the values',
    (tester) async {
      await pump(
        tester,
        locked(submit: const SubmitFailed(FuelErrorCode.offline)),
      );
      expect(
        find.text(tr(const Locale('en'), 'fuel.errors.offline')),
        findsOneWidget,
      );
      expect(find.textContaining('84'), findsWidgets);
      expect(find.byKey(const ValueKey('continue')), findsOneWidget);
      final button = tester.widget<FilledButton>(
        find.byKey(const ValueKey('continue')),
      );
      expect(button.onPressed, isNotNull);
    },
  );

  testWidgets('permission denied shows the camera message', (tester) async {
    await pump(tester, const CapturePermissionDenied(permanently: true));
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.permission_title')),
      findsOneWidget,
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.capture.open_settings')),
      findsOneWidget,
    );
    expectNoRawFuelKeys(tester);
  });

  testWidgets('tips show after one failed attempt', (tester) async {
    await pump(
      tester,
      const CaptureReadFailed(attempts: 1, canAskOwner: false),
    );
    expect(find.byKey(const ValueKey('rescan')), findsOneWidget);
    expect(find.byKey(const ValueKey('ask-owner')), findsNothing);
    expectNoRawFuelKeys(tester);
    await tester.tap(find.byKey(const ValueKey('rescan')));
    verify(() => cubit.rescan()).called(1);
  });
}
