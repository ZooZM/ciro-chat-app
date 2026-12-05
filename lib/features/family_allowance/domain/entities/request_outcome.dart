import 'package:equatable/equatable.dart';

import 'allowance_request.dart';
import 'child_summary.dart';
import 'money.dart';

/// Result of a parent approving a request (`{ request, summary }`).
class ApproveResult extends Equatable {
  final AllowanceRequest request;
  final ChildSummary summary;

  const ApproveResult({required this.request, required this.summary});

  @override
  List<Object?> get props => [request, summary];
}

/// A page of requests (`{ items, nextCursor }`).
class RequestPage extends Equatable {
  final List<AllowanceRequest> items;
  final String? nextCursor;

  const RequestPage({required this.items, this.nextCursor});

  @override
  List<Object?> get props => [items, nextCursor];
}

/// Result of unlinking a child: the balance that went back to the parent.
class UnlinkResult extends Equatable {
  final Money returned;

  const UnlinkResult(this.returned);

  @override
  List<Object?> get props => [returned];
}
