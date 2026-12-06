import 'dart:ui' show Size;

import '../entities/readings.dart';
import '../entities/scan_progress.dart';
import 'guide_box.dart';

/// Reads the odometer (and D.T.E.) from the camera. The stream ends after the
/// lock, or with an error when the recognizer fails three frames in a row.
abstract interface class DashboardReader {
  /// [readQr] also looks for the car QR code in the locked frame
  /// (dashboard-before only).
  Stream<ScanProgress<DashboardReading>> start(
    GuideBox box, {
    required Size previewSize,
    required bool readQr,
    required String sessionId,
    required String step,
  });

  /// Cancels everything. Closes nothing it does not own and deletes no files.
  Future<void> stop();
}
