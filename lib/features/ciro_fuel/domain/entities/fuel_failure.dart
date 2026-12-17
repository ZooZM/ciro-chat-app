import '../../../../core/error/failures.dart';

enum FuelErrorCode {
  offline,
  tagNotLinked,
  notAtStation,
  stationInactive,
  notDriverOfCar,
  carIncomplete,
  carBusy,
  sessionExpired,
  stepOutOfOrder,
  imageRejected,
  tankLevelTooHigh,
  pricesUnavailable,
  plateTaken,

  /// The scanned tag is paired with another car (FR-069).
  tagTaken,
  inviteExists,

  /// The invitation was already accepted or rejected.
  inviteAnswered,
  invalidInput,
  notFound,
  forbidden,
  checkoutEmailRequired,
  checkoutProfileIncomplete,
  checkoutUncertain,
  checkoutUnavailable,

  /// The camera could not start (no back camera, hardware error).
  cameraUnavailable,

  /// The text recognizer failed on three frames in a row.
  ocrUnavailable,
  unknown,
}

/// A failed Ciro Fuel call. Presentation shows `fuel.errors.<code.name>`;
/// [message] is for logs only (FR-008).
class FuelFailure extends Failure {
  const FuelFailure(
    this.code, {
    String message = '',
    this.statusCode,
    this.paymentId,
  }) : super(message);

  final FuelErrorCode code;
  final int? statusCode;

  /// Set on `checkoutUncertain` / `checkoutUnavailable` so the app can poll.
  final String? paymentId;

  @override
  List<Object?> get props => [message, code, statusCode, paymentId];
}
