import 'package:fpdart/fpdart.dart';

import '../entities/driver_invitation.dart';
import '../entities/fuel_failure.dart';
import '../entities/person.dart';

/// Drivers and invitations. The screens follow the cache (`watch*`); every
/// write goes to the server first and is never queued (constitution III).
abstract interface class DriversRepository {
  /// Invitations sent to me, newest first.
  Stream<List<DriverInvitation>> watchReceived();

  /// Invitations I sent, newest first.
  Stream<List<DriverInvitation>> watchSent();

  /// Names and photos of the people seen so far, by id.
  Stream<Map<String, Person>> watchPeople();

  /// `GET /driver-invitations/received` and `/sent`, written to the cache.
  Future<Either<FuelFailure, Unit>> refreshInvitations();

  /// `POST /driver-invitations` for [driverId] on [carId].
  Future<Either<FuelFailure, DriverInvitation>> invite({
    required String carId,
    required String driverId,
  });

  /// Accepts, then refreshes the invitations and the cars I drive.
  Future<Either<FuelFailure, Unit>> accept(String invitationId);

  Future<Either<FuelFailure, Unit>> reject(String invitationId);

  /// The owner withdraws an invitation (`DELETE /driver-invitations/:id`).
  Future<Either<FuelFailure, Unit>> cancel(String invitationId);

  /// `DELETE /cars/:carId/drivers/:driverId` (owner only).
  Future<Either<FuelFailure, Unit>> removeDriver({
    required String carId,
    required String driverId,
  });

  /// Ids of every driver of the owner; a 404 means none.
  Future<Either<FuelFailure, List<String>>> ownerDriverIds();
}
