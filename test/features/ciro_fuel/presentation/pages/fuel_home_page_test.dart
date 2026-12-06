import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockHome extends MockCubit<FuelHomeState> implements FuelHomeCubit {}

class _MockWallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockHome cubit;
  late _MockWallet wallet;
  setUp(() {
    cubit = _MockHome();
    wallet = _MockWallet();
    stub(wallet, const ParentWalletState(loaded: true));
    when(() => cubit.close()).thenAnswer((_) async {});
  });

  StartedSession open() => StartedSession(
    session: FuelSession(
      id: 'v1',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: SessionStatus.pumpDone,
      createdAt: DateTime.utc(2026, 5, 1, 8),
      updatedAt: DateTime.utc(2026, 5, 1, 8),
    ),
  );

  Future<void> pump(
    WidgetTester tester,
    FuelHomeState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const FuelHomePage(),
      providers: [
        BlocProvider<FuelHomeCubit>.value(value: cubit),
        BlocProvider<ParentWalletCubit>.value(value: wallet),
      ],
      extraRoutes: {
        '/wallet/fuel/start': (_) => const Scaffold(body: Text('START PAGE')),
        '/wallet/fuel/session/v1': (_) =>
            const Scaffold(body: Text('SESSION v1')),
      },
      locale: locale,
      textScale: 2,
    );
  }

  for (final locale in kLocales) {
    testWidgets('Start fueling is always there (${locale.languageCode})', (
      tester,
    ) async {
      await pump(tester, const FuelHomeState(loading: false), locale: locale);
      expect(find.byKey(const ValueKey('start-fueling')), findsOneWidget);
      expect(find.byKey(const ValueKey('resume-banner')), findsNothing);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('Start fueling opens the start page', (tester) async {
    await pump(tester, const FuelHomeState(loading: false));
    await tester.tap(find.byKey(const ValueKey('start-fueling')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('START PAGE'), findsOneWidget);
  });

  testWidgets('an open session shows the banner, which opens the session', (
    tester,
  ) async {
    await pump(tester, FuelHomeState(active: open(), loading: false));
    expect(find.byKey(const ValueKey('resume-banner')), findsOneWidget);
    expect(find.byKey(const ValueKey('start-fueling')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('resume')));
    await tester.tap(find.byKey(const ValueKey('resume')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('SESSION v1'), findsOneWidget);
  });
}
