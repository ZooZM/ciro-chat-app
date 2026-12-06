import 'package:fpdart/fpdart.dart';

import '../entities/fuel_failure.dart';
import '../entities/fuel_transaction.dart';
import '../entities/transaction_item.dart';

/// The owner's transactions (FR-080 – FR-083). The cache is the source for
/// the screens (`watch*`); a refresh only writes it (constitution III).
abstract interface class FuelTransactionsRepository {
  /// Newest first, with [filter] applied on the phone.
  Stream<TransactionHistory> watchHistory([
    TransactionFilter filter = TransactionFilter.none,
  ]);

  /// This Riyadh month's spending: completed payments only.
  Stream<MonthlyTotals> watchMonthlyTotals();

  /// One cached transaction with its names, or `null`.
  Stream<TransactionItem?> watchTransaction(String id);

  /// `GET /ciro-fuel-transactions/owner/:ownerId`, written to the cache.
  Future<Either<FuelFailure, Unit>> refresh();

  /// `GET /ciro-fuel-transactions/:id` (with B-16 detail), written to the cache.
  Future<Either<FuelFailure, FuelTransaction>> refreshTransaction(String id);

  /// When the list last came from the server.
  Future<DateTime?> lastSyncedAt();
}
