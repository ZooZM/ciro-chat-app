/// A parsed form field: a [value], or an [error] (the key under
/// `fuel.cars.errors.`).
class Parsed<T> {
  const Parsed.ok(T this.value) : error = null;
  const Parsed.error(String this.error) : value = null;

  final T? value;
  final String? error;

  bool get isValid => error == null;
}

/// Tank capacity and total km as typed in the car form (FR-061).
class CarInputRules {
  CarInputRules._();

  static const int maxTankMl = 300000;
  static const int maxKm = 1999999;

  /// Arabic-Indic digits and the Arabic decimal separator become ASCII.
  static String asciiDigits(String input) {
    final b = StringBuffer();
    for (final unit in input.trim().runes) {
      if (unit >= 0x0660 && unit <= 0x0669) {
        b.writeCharCode(0x30 + unit - 0x0660);
      } else if (unit >= 0x06F0 && unit <= 0x06F9) {
        b.writeCharCode(0x30 + unit - 0x06F0);
      } else if (unit == 0x066B || unit == 0x066C || unit == 0x002C) {
        b.write('.');
      } else {
        b.writeCharCode(unit);
      }
    }
    return b.toString();
  }

  /// Liters → ml. More than 0, at most 300 L, up to 3 decimals.
  static Parsed<int> parseLiters(String input) {
    final s = asciiDigits(input);
    if (s.isEmpty) return const Parsed.error('required');
    if (!RegExp(r'^\d+(\.\d*)?$').hasMatch(s)) {
      return const Parsed.error('invalid');
    }
    final parts = s.split('.');
    final frac = parts.length > 1 ? parts[1] : '';
    if (frac.length > 3) return const Parsed.error('decimals');
    final ml = int.parse(parts[0]) * 1000 + int.parse(frac.padRight(3, '0'));
    if (ml <= 0 || ml > maxTankMl) return const Parsed.error('tank_range');
    return Parsed.ok(ml);
  }

  /// Total km: a whole number from 0 to 1,999,999.
  static Parsed<int> parseKm(String input) {
    final s = asciiDigits(input);
    if (s.isEmpty) return const Parsed.error('required');
    if (!RegExp(r'^\d+$').hasMatch(s)) return const Parsed.error('km_invalid');
    final km = int.tryParse(s);
    if (km == null || km > maxKm) return const Parsed.error('km_range');
    return Parsed.ok(km);
  }
}
