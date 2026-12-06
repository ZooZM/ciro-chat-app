import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';

/// The one light haptic when a reading locks (FR-022, research R32).
@injectable
class ReadingLockFeedback {
  Future<void> lock() => HapticFeedback.lightImpact();
}
