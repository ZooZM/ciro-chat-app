import 'package:equatable/equatable.dart';

import 'activity_item.dart';
import 'child_summary.dart';
import 'money.dart';

/// Outcome of one simulated card purchase (dev simulator, FR-060).
class SimulatedPurchase extends Equatable {
  final String transactionId;
  final bool approved;
  final DeclineReason? declineReason;
  final ChildSummary? summary;

  const SimulatedPurchase({
    required this.transactionId,
    required this.approved,
    this.declineReason,
    this.summary,
  });

  @override
  List<Object?> get props => [transactionId, approved, declineReason, summary];
}

enum RefundRecipient {
  child('child'),
  formerParent('former_parent');

  const RefundRecipient(this.wireName);

  final String wireName;

  static RefundRecipient fromWire(String? value) =>
      value == formerParent.wireName ? formerParent : child;
}

class SimulatedRefund extends Equatable {
  final String transactionId;
  final RefundRecipient creditedTo;
  final ChildSummary? summary;

  const SimulatedRefund({
    required this.transactionId,
    required this.creditedTo,
    this.summary,
  });

  @override
  List<Object?> get props => [transactionId, creditedTo, summary];
}

/// Simulated funding of the signed-in user's wallet (FR-061).
class ParentTopUp extends Equatable {
  final String entryId;
  final Money balance;

  const ParentTopUp({required this.entryId, required this.balance});

  @override
  List<Object?> get props => [entryId, balance];
}

/// Result of running a scheduled job right away (`payouts`, `reminders`, `request-expiry`).
class JobRun extends Equatable {
  final String job;
  final int processed;

  const JobRun({required this.job, required this.processed});

  @override
  List<Object?> get props => [job, processed];
}
