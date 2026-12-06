import 'dart:ui' show Size;

import '../entities/readings.dart';
import '../entities/scan_progress.dart';
import 'guide_box.dart';

/// Reads liters, unit price and total from the pump display.
abstract interface class PumpReader {
  Stream<ScanProgress<PumpReading>> start(
    GuideBox box, {
    required Size previewSize,
    required String sessionId,
  });

  Future<void> stop();
}
