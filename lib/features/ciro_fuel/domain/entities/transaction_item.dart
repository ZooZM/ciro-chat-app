import 'package:equatable/equatable.dart';

import 'car.dart';
import 'fuel_transaction.dart';
import 'person.dart';
import 'station.dart';

/// A transaction with the names a row shows. The names come from the cache
/// (cars, people, stations) or from the B-16 detail; any may be missing.
class TransactionItem extends Equatable {
  const TransactionItem({
    required this.transaction,
    this.car,
    this.driver,
    this.station,
  });

  final FuelTransaction transaction;
  final Car? car;
  final Person? driver;
  final Station? station;

  /// The owner fueled their own car.
  bool get driverIsOwner => transaction.driverId == transaction.ownerId;

  @override
  List<Object?> get props => [transaction, car, driver, station];
}

/// The history screen's data: the filtered rows and what the filters offer.
class TransactionHistory extends Equatable {
  const TransactionHistory({
    this.items = const [],
    this.totalCount = 0,
    this.cars = const [],
    this.drivers = const [],
    this.months = const [],
  });

  /// Newest first, after the filters.
  final List<TransactionItem> items;

  /// How many transactions exist before filtering.
  final int totalCount;

  /// The owner's cars (a car filter can pick any of them).
  final List<Car> cars;

  /// People who fueled one of the owner's cars.
  final List<Person> drivers;

  /// Riyadh months with at least one transaction, newest first.
  final List<DateTime> months;

  @override
  List<Object?> get props => [items, totalCount, cars, drivers, months];
}
