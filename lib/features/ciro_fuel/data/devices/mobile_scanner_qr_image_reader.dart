import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../domain/services/qr_image_reader.dart';

/// Finds the car QR code in the evidence JPEG with `mobile_scanner` (R4), so
/// the app has one barcode path. The controller lives only for the call.
@Injectable(as: QrImageReader)
class MobileScannerQrImageReader implements QrImageReader {
  /// Test seam: runs the analysis on [path].
  @visibleForTesting
  Future<BarcodeCapture?> Function(String path)? analyze;

  @override
  Future<String?> readQr(String imagePath) async {
    final run = analyze;
    BarcodeCapture? capture;
    if (run != null) {
      capture = await run(imagePath);
    } else {
      final controller = MobileScannerController(
        autoStart: false,
        formats: const [BarcodeFormat.qrCode],
      );
      try {
        capture = await controller.analyzeImage(
          imagePath,
          formats: const [BarcodeFormat.qrCode],
        );
      } finally {
        await controller.dispose();
      }
    }
    if (capture == null) return null;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) return v;
    }
    return null;
  }
}
