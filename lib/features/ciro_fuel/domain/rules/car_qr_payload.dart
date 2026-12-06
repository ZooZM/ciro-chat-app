/// Parses the car QR code (contracts/nfc-qr.md §2). Returns the tag id,
/// upper-cased, or `null` for anything that is not a Ciro Fuel car code.
String? parseCarQrPayload(String? raw) {
  if (raw == null) return null;
  final text = raw.trim();
  const prefix = 'ciro-fuel:car:';
  final id = text.toLowerCase().startsWith(prefix)
      ? text.substring(prefix.length)
      : text;
  return _hexId.hasMatch(id) ? id.toUpperCase() : null;
}

final _hexId = RegExp(r'^[0-9A-Fa-f]{8,32}$');
