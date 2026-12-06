import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';
import 'readings.dart';

/// One update from a reader: the field chips, and the lock when it happens.
class ScanProgress<R> extends Equatable {
  const ScanProgress({required this.fields, this.locked, this.evidence});

  final Map<ScanField, ScanFieldState> fields;

  /// Non-null once locked.
  final R? locked;

  /// With [locked].
  final EvidencePhoto? evidence;

  bool get isLocked => locked != null;

  @override
  List<Object?> get props => [fields, locked, evidence];
}
