import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/rejection_detail_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/history/rejection_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockCubit extends MockCubit<RejectionDetailState>
    implements RejectionDetailCubit {}

void main() {
  setUpAll(initUiTests);

  late _MockCubit cubit;
  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.load()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    RejectionDetailState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const RejectionDetailPage(),
      providers: [BlocProvider<RejectionDetailCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
      height: 2400,
    );
  }

  final at = DateTime.utc(2026, 5, 10, 8, 30);
  final session = FuelSession(
    id: 'v1',
    carId: 'c1',
    driverId: 'd1',
    stationId: 'st1',
    status: SessionStatus.rejected,
    fuelType: FuelType.gasoline95,
    litersMl: 44720,
    unitPriceMilli: 2180,
    totalHalalas: 9749,
    publishedPriceMilli: 2330,
    calculatedTotalHalalas: 10420,
    rejectionReasons: const [
      RejectionReason.unitPriceMismatch,
      RejectionReason.totalMismatch,
    ],
    createdAt: at,
    updatedAt: at,
    completedAt: at,
  );
  final full = RejectionDetailState(
    session: session,
    loading: false,
    car: Car(
      id: 'c1',
      ownerId: 'o1',
      relation: CarRelation.owner,
      brand: 'Toyota',
      model: 'Camry',
      licensePlate: 'ABD1234',
      vehicleCategory: VehicleCategory.sedan,
      updatedAt: at,
    ),
    driver: const Person(id: 'd1', name: 'Sara'),
    station: const Station(
      id: 'st1',
      name: 'Olaya Station',
      address: 'x',
      lat: 1,
      lng: 1,
      fuelTypes: {FuelType.gasoline95},
      isActive: true,
    ),
  );

  for (final locale in kLocales) {
    testWidgets(
      'car, driver, station, time and every reason in ${locale.languageCode}',
      (tester) async {
        await pump(tester, full, locale: locale);
        expect(find.text('Toyota Camry'), findsOneWidget);
        expect(find.text('Sara'), findsOneWidget);
        expect(find.text('Olaya Station'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('reason-unitPriceMismatch')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reason-totalMismatch')),
          findsOneWidget,
        );
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      },
    );
  }

  testWidgets('names that are not cached fall back to plain words', (
    tester,
  ) async {
    await pump(tester, RejectionDetailState(session: session, loading: false));
    expect(find.text('A car'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reason-unitPriceMismatch')),
      findsOneWidget,
    );
  });

  testWidgets('loading shows a spinner', (tester) async {
    await pump(tester, const RejectionDetailState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('offline shows the error and Retry reloads', (tester) async {
    await pump(
      tester,
      const RejectionDetailState(loading: false, error: FuelErrorCode.offline),
    );
    expect(find.byKey(const ValueKey('rejection-retry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('rejection-retry')));
    verify(() => cubit.load()).called(1);
  });

  testWidgets('not found says so and offers no Retry', (tester) async {
    await pump(
      tester,
      const RejectionDetailState(loading: false, error: FuelErrorCode.notFound),
    );
    expect(find.byKey(const ValueKey('rejection-not-found')), findsOneWidget);
    expect(find.byKey(const ValueKey('rejection-retry')), findsNothing);
  });
}
