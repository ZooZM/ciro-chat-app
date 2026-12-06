/// Finds a QR code in a picture (R4). `null` when there is none.
abstract interface class QrImageReader {
  Future<String?> readQr(String imagePath);
}
