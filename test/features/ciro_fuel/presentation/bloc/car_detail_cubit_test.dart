import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Cars extends Mock implements CarsRepository {}

void main() {
  late _Cars cars;
  late StreamController<Car?> stream;
  late CarDetailCubit cubit;

  Car car({
    bool tag = true,
    CarRelation relation = CarRelation.owner,
    OwnershipCategory? category = OwnershipCategory.private,
  }) => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: relation,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: tag,
    ownershipCategory: category,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  setUpAll(() {
    registerFallbackValue(car());
    registerFallbackValue(OwnershipCategory.private);
  });

  setUp(() {
    cars = _Cars();
    stream = StreamController<Car?>.broadcast();
    when(() => cars.watchCar('c1')).thenAnswer((_) => stream.stream);
    when(() => cars.refreshCar('c1')).thenAnswer((_) async => right(car()));
    cubit = CarDetailCubit(cars);
  });
  tearDown(() async {
    await cubit.close();
    await stream.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  test('shows the cached car and asks the server for a fresh one', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    expect(cubit.state.car?.brand, 'Toyota');
    expect(cubit.state.loaded, isTrue);
    expect(cubit.state.isOwner, isTrue);
    verify(() => cars.refreshCar('c1')).called(1);
  });

  test('a car with no tag is reported through the entity', () async {
    await cubit.open('c1');
    stream.add(car(tag: false));
    await pump();
    expect(cubit.state.car!.hasTag, isFalse);
    expect(cubit.state.car!.canBeFueled, isFalse);
  });

  test('a driver sees the car but is not its owner', () async {
    await cubit.open('c1');
    stream.add(car(relation: CarRelation.driver));
    await pump();
    expect(cubit.state.isOwner, isFalse);
  });

  test('a failed refresh keeps the cached car, no error', () async {
    when(() => cars.refreshCar('c1'))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.open('c1');
    stream.add(car());
    await pump();
    await cubit.refresh();
    expect(cubit.state.car, isNotNull);
    expect(cubit.state.error, isNull);
  });

  test('a failed refresh with nothing cached shows the error', () async {
    when(() => cars.refreshCar('c1'))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.notFound)));
    await cubit.open('c1');
    expect(cubit.state.error, FuelErrorCode.notFound);
  });

  test('change category goes to the repository', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.changeCategory(any(), OwnershipCategory.business))
        .thenAnswer((_) async => right(car(category: OwnershipCategory.business)));
    await cubit.changeCategory(OwnershipCategory.business);
    verify(() => cars.changeCategory(any(), OwnershipCategory.business)).called(1);
    expect(cubit.state.busy, isFalse);
  });

  test('the same category is not sent again', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    await cubit.changeCategory(OwnershipCategory.private);
    verifyNever(() => cars.changeCategory(any(), any()));
  });

  test('a failed category change shows the error', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.changeCategory(any(), any()))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.changeCategory(OwnershipCategory.family);
    expect(cubit.state.error, FuelErrorCode.offline);
  });

  test('delete (after the dialog) removes the car and reports it', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.deleteCar('c1')).thenAnswer((_) async => right(unit));
    await cubit.delete();
    expect(cubit.state.deleted, isTrue);
    verify(() => cars.deleteCar('c1')).called(1);
  });

  test('delete while offline keeps the car and says so', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.deleteCar('c1'))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.delete();
    expect(cubit.state.deleted, isFalse);
    expect(cubit.state.error, FuelErrorCode.offline);
    expect(cubit.state.car, isNotNull);
  });

  test('delete during an open session says the car is busy', () async {
    await cubit.open('c1');
    stream.add(car());
    await pump();
    when(() => cars.deleteCar('c1'))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.carBusy)));
    await cubit.delete();
    expect(cubit.state.error, FuelErrorCode.carBusy);
  });

  test('closing stops listening', () async {
    await cubit.open('c1');
    await cubit.close();
    expect(stream.hasListener, isFalse);
  });
}
