import 'package:equatable/equatable.dart';

sealed class PositionResult extends Equatable {
  const PositionResult();

  @override
  List<Object?> get props => const [];
}

final class PositionGranted extends PositionResult {
  const PositionGranted(this.lat, this.lng, this.accuracyM);

  final double lat;
  final double lng;
  final double accuracyM;

  @override
  List<Object?> get props => [lat, lng, accuracyM];
}

final class PositionDenied extends PositionResult {
  const PositionDenied();
}

final class PositionDeniedForever extends PositionResult {
  const PositionDeniedForever();
}

final class PositionServiceOff extends PositionResult {
  const PositionServiceOff();
}

final class PositionTimeout extends PositionResult {
  const PositionTimeout();
}

/// The phone's position at the pump (R15). No `BuildContext`, no geocoding.
abstract interface class CurrentPositionReader {
  Future<PositionResult> currentPosition();
}
