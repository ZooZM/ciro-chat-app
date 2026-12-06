import 'dart:async';

import '../datasources/fuel_local_data_source.dart';

/// A stream of [read] that emits on listen and after each change to [table].
/// Reads run one after another, so a burst of writes gives ordered emissions.
Stream<T> watchTable<T>(
  FuelLocalDataSource local,
  FuelTable table,
  Future<T> Function() read,
) {
  late final StreamController<T> controller;
  StreamSubscription<FuelTable>? sub;
  var chain = Future<void>.value();
  Future<void> emit() async {
    final value = await read();
    if (!controller.isClosed) controller.add(value);
  }

  controller = StreamController<T>(
    onListen: () {
      sub = local.watch(table).listen((_) => chain = chain.then((_) => emit()));
      chain = chain.then((_) => emit());
    },
    onCancel: () => sub?.cancel(),
  );
  return controller.stream;
}

/// Like [watchTable] for a read that joins several [tables].
Stream<T> watchTables<T>(
  FuelLocalDataSource local,
  Set<FuelTable> tables,
  Future<T> Function() read,
) {
  late final StreamController<T> controller;
  StreamSubscription<FuelTable>? sub;
  var chain = Future<void>.value();
  Future<void> emit() async {
    final value = await read();
    if (!controller.isClosed) controller.add(value);
  }

  controller = StreamController<T>(
    onListen: () {
      sub = local.changes
          .where(tables.contains)
          .listen((_) => chain = chain.then((_) => emit()));
      chain = chain.then((_) => emit());
    },
    onCancel: () => sub?.cancel(),
  );
  return controller.stream;
}
