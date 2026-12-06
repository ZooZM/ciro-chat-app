import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';

class CarDetailState extends Equatable {
  const CarDetailState({
    this.car,
    this.loaded = false,
    this.busy = false,
    this.error,
    this.deleted = false,
  });

  final Car? car;

  /// The cache has answered once.
  final bool loaded;

  /// A change or delete is on its way to the server.
  final bool busy;
  final FuelErrorCode? error;
  final bool deleted;

  /// Edit and Delete are the owner's; a driver sees the car read-only (FR-068).
  bool get isOwner => car?.relation == CarRelation.owner;

  CarDetailState copyWith({
    Car? car,
    bool clearCar = false,
    bool? loaded,
    bool? busy,
    FuelErrorCode? error,
    bool clearError = false,
    bool? deleted,
  }) => CarDetailState(
    car: clearCar ? null : (car ?? this.car),
    loaded: loaded ?? this.loaded,
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    deleted: deleted ?? this.deleted,
  );

  @override
  List<Object?> get props => [car, loaded, busy, error, deleted];
}

/// One car. The screen follows the cache; a refresh only writes it.
@injectable
class CarDetailCubit extends Cubit<CarDetailState> {
  CarDetailCubit(this._cars) : super(const CarDetailState());

  final CarsRepository _cars;
  StreamSubscription<Car?>? _sub;
  String? _id;

  Future<void> open(String id) async {
    _id = id;
    await _sub?.cancel();
    _sub = _cars.watchCar(id).listen((car) {
      if (isClosed) return;
      emit(
        car == null && state.deleted
            ? state.copyWith(loaded: true)
            : state.copyWith(
                car: car,
                clearCar: car == null,
                loaded: true,
                clearError: car != null,
              ),
      );
    });
    await refresh();
  }

  Future<void> refresh() async {
    final id = _id;
    if (id == null) return;
    final result = await _cars.refreshCar(id);
    if (isClosed) return;
    result.fold((f) {
      // A failed refresh keeps the cached car on screen.
      if (state.car == null) emit(state.copyWith(error: f.code));
    }, (_) => emit(state.copyWith(clearError: true)));
  }

  Future<void> changeCategory(OwnershipCategory category) async {
    final car = state.car;
    if (car == null || state.busy || car.ownershipCategory == category) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _cars.changeCategory(car, category);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, error: f.code)),
      (_) => emit(state.copyWith(busy: false)),
    );
  }

  /// Called after the owner confirms the dialog.
  Future<void> delete() async {
    final car = state.car;
    if (car == null || state.busy) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _cars.deleteCar(car.id);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, error: f.code)),
      (_) => emit(state.copyWith(busy: false, deleted: true)),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
