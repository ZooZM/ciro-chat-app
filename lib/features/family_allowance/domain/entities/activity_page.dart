import 'package:equatable/equatable.dart';

import 'activity_item.dart';

/// One page of the activity list (`{ items, nextCursor }`, newest first).
class ActivityPage extends Equatable {
  final List<ActivityItem> items;
  final String? nextCursor;

  const ActivityPage({required this.items, this.nextCursor});

  bool get hasMore => nextCursor != null;

  @override
  List<Object?> get props => [items, nextCursor];
}
