import 'package:equatable/equatable.dart';

import 'child_summary.dart';
import 'money.dart';

/// Result of a parent top-up or pull-back (contracts/rest-api.md).
class MoneyMoveResult extends Equatable {
  final String entryId;
  final Money parentBalance;
  final ChildSummary summary;

  const MoneyMoveResult({
    required this.entryId,
    required this.parentBalance,
    required this.summary,
  });

  @override
  List<Object?> get props => [entryId, parentBalance, summary];
}

/// Result of "Pay now" on a failed payout (FR-032).
class PayNowResult extends Equatable {
  final String payoutId;
  final String month;
  final String status;
  final Money amount;
  final ChildSummary summary;

  const PayNowResult({
    required this.payoutId,
    required this.month,
    required this.status,
    required this.amount,
    required this.summary,
  });

  @override
  List<Object?> get props => [payoutId, month, status, amount, summary];
}

class CardInfo extends Equatable {
  final String cardId;
  final String last4;
  final CardStatus status;
  final String provider;

  const CardInfo({
    required this.cardId,
    required this.last4,
    required this.status,
    required this.provider,
  });

  @override
  List<Object?> get props => [cardId, last4, status, provider];
}
