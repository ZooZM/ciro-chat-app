import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/station.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/drivers_repository.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/repositories/stations_repository.dart';

class RejectionDetailState extends Equatable {
  const RejectionDetailState({
    this.session,
    this.car,
    this.driver,
    this.station,
    this.loading = true,
    this.error,
  });

  final FuelSession? session;
  final Car? car;
  final Person? driver;
  final Station? station;
  final bool loading;
  final FuelErrorCode? error;

  bool get notFound => error == FuelErrorCode.notFound;

  @override
  List<Object?> get props => [session, car, driver, station, loading, error];
}

/// The reasons page a rejected-fueling push opens (FR-053, FR-058): car,
/// driver, station, date and time and every reason. The owner reads the
/// driver's session (B-16). Nothing is cached: it needs a connection, and a
/// failed read offers Retry.
@injectable
class RejectionDetailCubit extends Cubit<RejectionDetailState> {
  RejectionDetailCubit(
    this._sessions,
    this._cars,
    this._stations,
    this._drivers,
  ) : super(const RejectionDetailState());

  final FuelSessionRepository _sessions;
  final CarsRepository _cars;
  final StationsRepository _stations;
  final DriversRepository _drivers;
  String? _id;

  Future<void> open(String id) async {
    _id = id;
    await load();
  }

  Future<void> load() async {
    final id = _id;
    if (id == null) return;
    emit(const RejectionDetailState());
    final result = await _sessions.loadSession(id);
    if (isClosed) return;
    await result.fold(
      (f) async => emit(RejectionDetailState(loading: false, error: f.code)),
      (session) async {
        // Show the reasons at once; the names follow from the caches.
        emit(RejectionDetailState(session: session, loading: false));
        final names = await Future.wait<Object?>([
          _car(session.carId),
          _station(session.stationId),
          _driver(session.driverId),
        ]);
        if (isClosed) return;
        emit(
          RejectionDetailState(
            session: session,
            car: names[0] as Car?,
            station: names[1] as Station?,
            driver: names[2] as Person?,
            loading: false,
          ),
        );
      },
    );
  }

  Future<Car?> _car(String id) async {
    try {
      final cached = await _cars.watchCar(id).first;
      if (cached != null) return cached;
      return (await _cars.refreshCar(id)).toNullable();
    } catch (_) {
      return null;
    }
  }

  Future<Station?> _station(String id) async {
    try {
      return (await _stations.getStation(id)).toNullable();
    } catch (_) {
      return null;
    }
  }

  Future<Person?> _driver(String id) async {
    try {
      final people = await _drivers.watchPeople().first;
      return people[id];
    } catch (_) {
      return null;
    }
  }
}
