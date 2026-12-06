import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/car_draft.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/rules/car_input_rules.dart';
import '../../domain/rules/plate_rules.dart';
import '../../domain/services/car_photo_picker.dart';

enum CarFormField { brand, model, plate, tank, km }

class CarFormState extends Equatable {
  const CarFormState({
    this.draft = const CarDraft(),
    this.editing,
    this.touched = const {},
    this.sending = false,
    this.error,
    this.saved,
  });

  final CarDraft draft;

  /// The car being edited, or `null` when adding.
  final Car? editing;

  /// Fields the user has typed in: errors show only for these.
  final Set<CarFormField> touched;
  final bool sending;

  /// Why the last Save failed.
  final FuelErrorCode? error;

  /// Set once the server has the car.
  final Car? saved;

  bool get isEdit => editing != null;

  /// The error key under `fuel.cars.errors.` (or `plate_error.`), per field.
  String? errorFor(CarFormField field) {
    if (!touched.contains(field)) return null;
    return _rawError(field);
  }

  String? _rawError(CarFormField field) => switch (field) {
    CarFormField.brand => draft.brand.trim().isEmpty ? 'required' : null,
    CarFormField.model => draft.model.trim().isEmpty ? 'required' : null,
    CarFormField.plate => PlateRules.validate(draft.plateInput).error?.name,
    CarFormField.tank => CarInputRules.parseLiters(draft.tankCapacityInput).error,
    CarFormField.km => CarInputRules.parseKm(draft.lifetimeKmInput).error,
  };

  /// Save is enabled only when every required field is valid, the photo is
  /// there and nothing is being sent (FR-061).
  bool get canSave =>
      !sending &&
      saved == null &&
      CarFormField.values.every((f) => _rawError(f) == null) &&
      draft.vehicleCategory != null &&
      draft.fuelType != null &&
      draft.hasPhoto;

  CarFormState copyWith({
    CarDraft? draft,
    Set<CarFormField>? touched,
    bool? sending,
    FuelErrorCode? error,
    bool clearError = false,
    Car? saved,
  }) => CarFormState(
    draft: draft ?? this.draft,
    editing: editing,
    touched: touched ?? this.touched,
    sending: sending ?? this.sending,
    error: clearError ? null : (error ?? this.error),
    saved: saved ?? this.saved,
  );

  @override
  List<Object?> get props => [draft, editing, touched, sending, error, saved];
}

/// Add and edit car (FR-061 – FR-064). A save needs the server: there is no
/// offline queue.
@injectable
class CarFormCubit extends Cubit<CarFormState> {
  CarFormCubit(this._cars, this._photos) : super(const CarFormState());

  final CarsRepository _cars;
  final CarPhotoPicker _photos;

  /// Fills the form from [car] for an edit.
  void startEdit(Car car) {
    String liters(int? ml) {
      if (ml == null) return '';
      final whole = ml ~/ 1000;
      final frac = (ml % 1000).toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '');
      return frac.isEmpty ? '$whole' : '$whole.$frac';
    }

    emit(
      CarFormState(
        editing: car,
        draft: CarDraft(
          brand: car.brand,
          model: car.model,
          plateInput: car.licensePlate,
          vehicleCategory: car.vehicleCategory,
          fuelType: car.fuelType,
          tankCapacityInput: liters(car.tankCapacityMl),
          lifetimeKmInput: '${car.lifetimeKm}',
          uploadedPhotoUrl: car.imageUrl,
          ownershipCategory: car.ownershipCategory ?? OwnershipCategory.private,
        ),
      ),
    );
  }

  void _edit(CarDraft draft, CarFormField? field) => emit(
    state.copyWith(
      draft: draft,
      touched: field == null ? null : {...state.touched, field},
      clearError: true,
    ),
  );

  void setBrand(String v) => _edit(state.draft.copyWith(brand: v), CarFormField.brand);
  void setModel(String v) => _edit(state.draft.copyWith(model: v), CarFormField.model);
  void setPlate(String v) => _edit(state.draft.copyWith(plateInput: v), CarFormField.plate);
  void setTank(String v) =>
      _edit(state.draft.copyWith(tankCapacityInput: v), CarFormField.tank);
  void setKm(String v) =>
      _edit(state.draft.copyWith(lifetimeKmInput: v), CarFormField.km);
  void setVehicleCategory(VehicleCategory v) =>
      _edit(state.draft.copyWith(vehicleCategory: v), null);
  void setFuelType(FuelType v) => _edit(state.draft.copyWith(fuelType: v), null);
  void setOwnership(OwnershipCategory v) =>
      _edit(state.draft.copyWith(ownershipCategory: v), null);

  Future<void> pickPhoto(PhotoSource source) async {
    final path = await _photos.pick(source);
    if (isClosed || path == null) return;
    _edit(state.draft.copyWith(localPhotoPath: path), null);
  }

  Future<void> save() async {
    if (!state.canSave) return;
    emit(state.copyWith(sending: true, clearError: true));
    final editing = state.editing;
    final result = editing == null
        ? await _cars.addCar(state.draft)
        : await _cars.updateCar(editing.id, state.draft);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(sending: false, error: f.code)),
      (car) => emit(state.copyWith(sending: false, saved: car)),
    );
  }
}
