import 'dart:typed_data';

/// Tag UID bytes → uppercase hex with no separators (contracts/nfc-qr.md §1).
/// Empty → `null`.
String? nfcTagIdFromBytes(Uint8List bytes) {
  if (bytes.isEmpty) return null;
  final b = StringBuffer();
  for (final byte in bytes) {
    b.write(byte.toRadixString(16).padLeft(2, '0'));
  }
  return b.toString().toUpperCase();
}
