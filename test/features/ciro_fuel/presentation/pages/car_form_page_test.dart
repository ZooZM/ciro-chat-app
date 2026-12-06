import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_photo_picker.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_form_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/cars/car_form_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _Cars extends Mock implements CarsRepository {}

class _Photos extends Mock implements CarPhotoPicker {}

class _FakeDraft extends Fake implements CarDraft {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
    registerFallbackValue(_FakeDraft());
    registerFallbackValue(PhotoSource.camera);
  });

  late _Cars cars;
  late _Photos photos;
  late CarFormCubit cubit;

  final saved = Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    lifetimeKm: 1000,
    imageUrl: '/uploads/a.jpg',
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  setUp(() {
    cars = _Cars();
    photos = _Photos();
    cubit = CarFormCubit(cars, photos);
    when(() => photos.pick(any())).thenAnswer((_) async => '/tmp/none.jpg');
  });
  tearDown(() => cubit.close());

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double scale = 2,
  }) => pumpUi(
    tester,
    const CarFormPage(),
    providers: [BlocProvider<CarFormCubit>.value(value: cubit)],
    locale: locale,
    textScale: scale,
    height: 2600,
  );

  Finder field(String key) => find.byKey(ValueKey('$key-new'));

  Future<void> type(WidgetTester tester, String key, String text) async {
    await tester.enterText(field(key), text);
    await tester.pump();
  }

  Future<void> fillValid(WidgetTester tester) async {
    await type(tester, 'car-brand', 'Toyota');
    await type(tester, 'car-model', 'Camry');
    await type(tester, 'car-plate', 'abd 1234');
    await type(tester, 'car-tank', '60');
    await type(tester, 'car-km', '1000');
    cubit
      ..setVehicleCategory(VehicleCategory.sedan)
      ..setFuelType(FuelType.gasoline95);
    await tester.pump();
  }

  Future<void> addPhoto(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const ValueKey('car-photo-button')));
    await tester.tap(find.byKey(const ValueKey('car-photo-button')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('photo-gallery')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  bool saveEnabled(WidgetTester tester) =>
      tester.widget<FilledButton>(find.byKey(const ValueKey('car-save'))).onPressed != null;

  for (final locale in kLocales) {
    testWidgets('lays out in ${locale.languageCode} with the plate help', (tester) async {
      await pump(tester, locale: locale);
      expect(find.text(tr(locale, 'fuel.cars.plate_help')), findsOneWidget);
      expect(saveEnabled(tester), isFalse);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('a plate with a letter KSA does not use says so', (tester) async {
    await pump(tester);
    await type(tester, 'car-plate', 'ABC1234');
    expect(find.text(tr(const Locale('en'), 'fuel.cars.plate_error.invalid')), findsOneWidget);
  });

  testWidgets('Latin and Arabic letters together get the mixed-script message', (tester) async {
    await pump(tester);
    await type(tester, 'car-plate', 'ABد1234');
    expect(find.text(tr(const Locale('en'), 'fuel.cars.plate_error.mixedScripts')), findsOneWidget);
  });

  testWidgets('an Arabic plate is accepted', (tester) async {
    await pump(tester);
    await type(tester, 'car-plate', 'أبد١٢٣٤');
    expect(find.textContaining('not a valid'), findsNothing);
    expect(cubit.state.errorFor(CarFormField.plate), isNull);
  });

  testWidgets('Save is disabled with no photo, enabled with one', (tester) async {
    await pump(tester);
    await fillValid(tester);
    expect(saveEnabled(tester), isFalse);
    expect(find.byKey(const ValueKey('photo-required')), findsOneWidget);
    await addPhoto(tester);
    expect(saveEnabled(tester), isTrue);
    expect(find.byKey(const ValueKey('photo-required')), findsNothing);
  });

  for (final bad in ['0', '300.5', '60.1234', 'abc']) {
    testWidgets('Save is disabled for a tank of "$bad"', (tester) async {
      await pump(tester);
      await fillValid(tester);
      await addPhoto(tester);
      expect(saveEnabled(tester), isTrue);
      await type(tester, 'car-tank', bad);
      expect(saveEnabled(tester), isFalse);
      expect(find.byType(TextFormField), findsWidgets);
    });
  }

  testWidgets('a tank error shows under the field', (tester) async {
    await pump(tester);
    await type(tester, 'car-tank', '0');
    expect(find.text(tr(const Locale('en'), 'fuel.cars.errors.tank_range')), findsOneWidget);
    await type(tester, 'car-tank', '60.1234');
    expect(find.text(tr(const Locale('en'), 'fuel.cars.errors.decimals')), findsOneWidget);
  });

  testWidgets('"already registered" keeps what was typed', (tester) async {
    when(() => cars.addCar(any()))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.plateTaken)));
    await pump(tester);
    await fillValid(tester);
    await addPhoto(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('car-save')));
    await tester.tap(find.byKey(const ValueKey('car-save')));
    await tester.pump();
    await tester.pump();
    expect(find.text(tr(const Locale('en'), 'fuel.errors.plateTaken')), findsOneWidget);
    expect(find.text('abd 1234'), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(saveEnabled(tester), isTrue, reason: 'the user can fix the plate and retry');
  });

  testWidgets('offline says the save needs a connection', (tester) async {
    when(() => cars.addCar(any()))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await pump(tester);
    await fillValid(tester);
    await addPhoto(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('car-save')));
    await tester.tap(find.byKey(const ValueKey('car-save')));
    await tester.pump();
    await tester.pump();
    expect(find.text(tr(const Locale('en'), 'fuel.errors.offline')), findsOneWidget);
  });

  testWidgets('the ownership choice is saved with the draft', (tester) async {
    await pump(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('ownership-business')));
    await tester.tap(find.byKey(const ValueKey('ownership-business')));
    await tester.pump();
    expect(cubit.state.draft.ownershipCategory, OwnershipCategory.business);
  });

  testWidgets('edit shows the car and the title says so', (tester) async {
    cubit.startEdit(saved);
    await pump(tester);
    expect(find.text(tr(const Locale('en'), 'fuel.cars.edit_title')), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);
    expect(find.text('ABD1234'), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
    expect(saveEnabled(tester), isTrue, reason: 'the existing photo counts');
  });
}
