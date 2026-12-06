import 'package:ciro_chat_app/features/ciro_fuel/data/devices/mobile_scanner_qr_image_reader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  test('returns the first non-empty QR value', () async {
    final reader = MobileScannerQrImageReader()
      ..analyze = (_) async => const BarcodeCapture(
            barcodes: [
              Barcode(rawValue: ''),
              Barcode(rawValue: 'ciro-fuel:car:ABC123'),
            ],
          );
    expect(await reader.readQr('/tmp/x.jpg'), 'ciro-fuel:car:ABC123');
  });

  test('returns null when there is no QR code', () async {
    final reader = MobileScannerQrImageReader()..analyze = (_) async => null;
    expect(await reader.readQr('/tmp/x.jpg'), isNull);
    reader.analyze = (_) async => const BarcodeCapture(barcodes: []);
    expect(await reader.readQr('/tmp/x.jpg'), isNull);
  });
}
