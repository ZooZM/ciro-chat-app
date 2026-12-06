import '../entities/fuel_enums.dart';

/// Reads the car's NFC tag id (contracts/nfc-qr.md §1). Nothing here mentions
/// a plugin type.
abstract interface class CarTagReader {
  Future<TagAvailability> availability();

  /// The tag UID as uppercase hex, or `null` when the driver cancels or the
  /// session times out.
  Future<String?> readTagId();

  Future<void> stop();
}
