import 'dart:async';

import 'package:injectable/injectable.dart';

/// Tells the live Fuel screens that the server has something new (a push
/// arrived). It carries no data on purpose: the listener refreshes from the
/// server, and the refresh writes the cache (constitution III). Never write
/// to the cache from a push payload.
@lazySingleton
class FuelEventBus {
  final StreamController<void> _changed = StreamController<void>.broadcast();

  Stream<void> get changed => _changed.stream;

  void notifyChanged() {
    if (!_changed.isClosed) _changed.add(null);
  }
}
