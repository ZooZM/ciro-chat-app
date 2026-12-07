import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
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
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refreshCars()).thenAnswer((_) async {});
    when(() => cubit.load()).thenAnswer((_) async {});
  });

  Car car(String id, {bool tag = true}) => Car(
    id: id,
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry $id',
    licensePlate: 'ABD123$id',
    vehicleCategory: VehicleCategory.sedan,
    hasTag: tag,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  Future<void> pump(
    WidgetTester tester,
    FuelHomeState state, {
    ParentWalletState? walletState,
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    stub(
      wallet,
      walletState ??
          ParentWalletState(
            loaded: true,
            wallet: ParentWallet(accountId: 'a', balance: const Money(125050)),
          ),
    );
    await pumpUi(
      tester,
      const FuelHomePage(),
      providers: [
        BlocProvider<FuelHomeCubit>.value(value: cubit),
        BlocProvider<ParentWalletCubit>.value(value: wallet),
      ],
      extraRoutes: {
        '/wallet/fuel/cars/new': (_) => const Scaffold(body: Text('NEW CAR')),
        '/wallet/fuel/cars/1': (_) => const Scaffold(body: Text('CAR 1')),
        '/wallet/fuel/top-up': (_) => const Scaffold(body: Text('TOP UP')),
      },
      locale: locale,
      textScale: 2,
    );
  }

  Future<void> go(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final locale in kLocales) {
    group(locale.languageCode, () {
      testWidgets('empty: explains Ciro Fuel and offers Add car', (tester) async {
        await pump(
          tester,
          const FuelHomeState(loading: false, carsLoaded: true),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('cars-empty')), findsOneWidget);
        expect(find.byKey(const ValueKey('empty-add-car')), findsOneWidget);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      testWidgets('populated: one tile per car, a no-tag badge only where needed', (
        tester,
      ) async {
        await pump(
          tester,
          FuelHomeState(
            loading: false,
            carsLoaded: true,
            cars: [car('1'), car('2', tag: false)],
          ),
          locale: locale,
        );
        await reveal(tester, find.byKey(const ValueKey('car-tile-2')));
        expect(find.byKey(const ValueKey('car-tile-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('car-tile-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('no-tag-1')), findsNothing);
        expect(find.byKey(const ValueKey('no-tag-2')), findsOneWidget);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });

      testWidgets('offline: the cached cars with "last updated"', (tester) async {
        await pump(
          tester,
          FuelHomeState(
            loading: false,
            carsLoaded: true,
            cars: [car('1')],
            carsError: FuelErrorCode.offline,
            carsSyncedAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
          locale: locale,
        );
        await reveal(tester, find.byKey(const ValueKey('car-tile-1')));
        expect(find.byKey(const ValueKey('cars-last-updated')), findsOneWidget);
        expect(find.byKey(const ValueKey('car-tile-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('cars-error')), findsNothing);
        expectNoOverflow(tester);
      });

      testWidgets('error with nothing cached: a message and Retry', (tester) async {
        await pump(
          tester,
          const FuelHomeState(
            loading: false,
            carsLoaded: true,
            carsError: FuelErrorCode.unknown,
          ),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('cars-error')), findsOneWidget);
        await reveal(tester, find.byKey(const ValueKey('cars-retry')));
        await tester.tap(find.byKey(const ValueKey('cars-retry')));
        verify(() => cubit.refreshCars()).called(1);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });
    });
  }

  testWidgets('the balance is hidden until tapped', (tester) async {
    await pump(tester, const FuelHomeState(loading: false, carsLoaded: true));
    expect(find.text('****'), findsOneWidget);
    expect(find.textContaining('1,250'), findsNothing);
    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pump();
    expect(find.text('****'), findsNothing);
    expect(find.textContaining('1,250'), findsOneWidget);
  });

  testWidgets('Top up, Add car and a car tile each open their page', (tester) async {
    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await tester.tap(find.byKey(const ValueKey('top-up')));
    await go(tester);
    expect(find.text('TOP UP'), findsOneWidget);

    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await reveal(tester, find.byKey(const ValueKey('add-car')));
    await tester.tap(find.byKey(const ValueKey('add-car')));
    await go(tester);
    expect(find.text('NEW CAR'), findsOneWidget);

    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await reveal(tester, find.byKey(const ValueKey('car-tile-1')));
    await tester.tap(find.byKey(const ValueKey('car-tile-1')));
    await go(tester);
    expect(find.text('CAR 1'), findsOneWidget);
  });
}
