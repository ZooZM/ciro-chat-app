import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car_draft.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_photo_picker.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_form_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Cars extends Mock implements CarsRepository {}

class _Photos extends Mock implements CarPhotoPicker {}

class _FakeDraft extends Fake implements CarDraft {}

void main() {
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
    tankCapacityMl: 60500,
    lifetimeKm: 1000,
    imageUrl: '/uploads/a.jpg',
    ownershipCategory: OwnershipCategory.family,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  setUpAll(() {
    registerFallbackValue(_FakeDraft());
    registerFallbackValue(PhotoSource.camera);
  });

  setUp(() {
    cars = _Cars();
    photos = _Photos();
    cubit = CarFormCubit(cars, photos);
  });
  tearDown(() => cubit.close());

  void fillValid() {
    cubit
      ..setBrand('Toyota')
      ..setModel('Camry')
      ..setPlate('abd 1234')
      ..setVehicleCategory(VehicleCategory.sedan)
      ..setFuelType(FuelType.gasoline95)
      ..setTank('60.5')
      ..setKm('1000');
  }

  test('nothing is valid at first and no error shows before typing', () {
    expect(cubit.state.canSave, isFalse);
    for (final f in CarFormField.values) {
      expect(cubit.state.errorFor(f), isNull);
    }
  });

  test('per-field errors show only after the field is touched', () {
    cubit.setBrand('');
    cubit.setPlate('ABC1234');
    cubit.setTank('0');
    cubit.setKm('12.5');
    expect(cubit.state.errorFor(CarFormField.brand), 'required');
    expect(cubit.state.errorFor(CarFormField.model), isNull);
    expect(cubit.state.errorFor(CarFormField.plate), 'invalid');
    expect(cubit.state.errorFor(CarFormField.tank), 'tank_range');
    expect(cubit.state.errorFor(CarFormField.km), 'km_invalid');
    cubit.setPlate('ABد1234');
    expect(cubit.state.errorFor(CarFormField.plate), 'mixedScripts');
  });

  test('Save needs every field and the photo', () async {
    fillValid();
    expect(cubit.state.canSave, isFalse, reason: 'no photo yet');
    when(() => photos.pick(PhotoSource.gallery)).thenAnswer((_) async => '/tmp/p.jpg');
    await cubit.pickPhoto(PhotoSource.gallery);
    expect(cubit.state.draft.localPhotoPath, '/tmp/p.jpg');
    expect(cubit.state.canSave, isTrue);
    cubit.setTank('301');
    expect(cubit.state.canSave, isFalse);
    cubit.setTank('60.1234');
    expect(cubit.state.canSave, isFalse);
    cubit.setTank('60');
    cubit.setKm('');
    expect(cubit.state.canSave, isFalse);
  });

  test('a cancelled photo pick changes nothing', () async {
    when(() => photos.pick(PhotoSource.camera)).thenAnswer((_) async => null);
    await cubit.pickPhoto(PhotoSource.camera);
    expect(cubit.state.draft.hasPhoto, isFalse);
  });

  test('save sends the draft, then reports the saved car', () async {
    fillValid();
    when(() => photos.pick(any())).thenAnswer((_) async => '/tmp/p.jpg');
    await cubit.pickPhoto(PhotoSource.camera);
    when(() => cars.addCar(any())).thenAnswer((_) async => right(saved));
    await cubit.save();
    expect(cubit.state.saved, saved);
    expect(cubit.state.sending, isFalse);
    expect(cubit.state.canSave, isFalse, reason: 'a saved form cannot be sent again');
    final sent = verify(() => cars.addCar(captureAny())).captured.single as CarDraft;
    expect(sent.plateInput, 'abd 1234');
    expect(sent.localPhotoPath, '/tmp/p.jpg');
  });

  test('save does nothing while the form is invalid', () async {
    await cubit.save();
    verifyNever(() => cars.addCar(any()));
  });

  test('a duplicate plate keeps the input and shows the error', () async {
    fillValid();
    when(() => photos.pick(any())).thenAnswer((_) async => '/tmp/p.jpg');
    await cubit.pickPhoto(PhotoSource.camera);
    when(() => cars.addCar(any()))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.plateTaken)));
    await cubit.save();
    expect(cubit.state.error, FuelErrorCode.plateTaken);
    expect(cubit.state.draft.plateInput, 'abd 1234');
    expect(cubit.state.saved, isNull);
    expect(cubit.state.canSave, isTrue, reason: 'the user can fix the plate and retry');
    cubit.setPlate('abd 1235');
    expect(cubit.state.error, isNull, reason: 'editing clears the old error');
  });

  test('offline shows the offline message and keeps everything', () async {
    fillValid();
    when(() => photos.pick(any())).thenAnswer((_) async => '/tmp/p.jpg');
    await cubit.pickPhoto(PhotoSource.camera);
    when(() => cars.addCar(any()))
        .thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    await cubit.save();
    expect(cubit.state.error, FuelErrorCode.offline);
    expect(cubit.state.draft.brand, 'Toyota');
  });

  test('a second tap while sending is ignored', () async {
    fillValid();
    when(() => photos.pick(any())).thenAnswer((_) async => '/tmp/p.jpg');
    await cubit.pickPhoto(PhotoSource.camera);
    when(() => cars.addCar(any())).thenAnswer((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return right(saved);
    });
    final first = cubit.save();
    await cubit.save();
    await first;
    verify(() => cars.addCar(any())).called(1);
  });

  group('edit', () {
    test('pre-fills the form from the car', () {
      cubit.startEdit(saved);
      final d = cubit.state.draft;
      expect(d.brand, 'Toyota');
      expect(d.plateInput, 'ABD1234');
      expect(d.tankCapacityInput, '60.5');
      expect(d.lifetimeKmInput, '1000');
      expect(d.uploadedPhotoUrl, '/uploads/a.jpg');
      expect(d.ownershipCategory, OwnershipCategory.family);
      expect(cubit.state.isEdit, isTrue);
      expect(cubit.state.canSave, isTrue, reason: 'the existing photo counts');
    });

    test('a whole tank has no decimals', () {
      cubit.startEdit(Car(
        id: 'c', ownerId: 'o', relation: CarRelation.owner, brand: 'a', model: 'b',
        licensePlate: 'ABD1', vehicleCategory: VehicleCategory.suv,
        tankCapacityMl: 60000, imageUrl: '/x.jpg', updatedAt: DateTime.utc(2026),
        fuelType: FuelType.diesel,
      ));
      expect(cubit.state.draft.tankCapacityInput, '60');
    });

    test('save calls update with the car id', () async {
      cubit.startEdit(saved);
      when(() => cars.updateCar('c1', any())).thenAnswer((_) async => right(saved));
      await cubit.save();
      verify(() => cars.updateCar('c1', any())).called(1);
      verifyNever(() => cars.addCar(any()));
    });
  });
}
