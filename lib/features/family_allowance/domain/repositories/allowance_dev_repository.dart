import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:fpdart/fpdart.dart';

import '../entities/money.dart';
import '../entities/simulation.dart';
import '../entities/spending_category.dart';

/// Hidden simulator (FR-060–062). Only reachable in builds compiled with
/// `ENABLE_DEV_TOOLS`; the backend removes these routes in production.
abstract class AllowanceDevRepository {
  /// A child simulates on their own card; a parent passes [childId].
  Future<Either<Failure, SimulatedPurchase>> simulatePurchase({
    String? childId,
    required String merchantName,
    required SpendingCategory category,
    required Money amount,
  });

  Future<Either<Failure, SimulatedRefund>> simulateRefund({
    String? childId,
    required String originalTransactionId,
    required Money amount,
  });

  /// Credits the signed-in user's wallet from the simulation account.
  Future<Either<Failure, ParentTopUp>> simulateParentTopUp({
    required Money amount,
    required String idempotencyKey,
  });

  /// `job` is `payouts`, `reminders` or `request-expiry`; [asOf] is optional.
  Future<Either<Failure, JobRun>> runJob({required String job, DateTime? asOf});
}
