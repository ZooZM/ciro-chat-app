import 'package:equatable/equatable.dart';

import 'number_normalizer.dart';
import 'ocr_snapshot.dart';

/// What the dashboard parser found in one frame.
class DashboardCandidate extends Equatable {
  const DashboardCandidate({required this.odometerKm, this.dteKm});

  final int odometerKm;

  /// Distance to empty, when the dashboard shows one.
  final int? dteKm;

  @override
  List<Object?> get props => [odometerKm, dteKm];

  @override
  String toString() => 'DashboardCandidate(odo: $odometerKm, dte: $dteKm)';
}

/// OcrSnapshot → [DashboardCandidate] (R8). Pure; never converts units: miles
/// give no candidate.
class DashboardTextParser {
  const DashboardTextParser();

  static const int maxOdometerKm = 1999999;
  static const int maxDteKm = 1500;

  static final _odoLabel = RegExp(r'odo|odometer|عداد|المسافة\s*الكلية');
  static final _dteLabel = RegExp(
    r'd\.?\s?t\.?\s?e\b|dte|range|rng|to\s*empty|المدى|المتبقي',
  );
  static final _ignoreBefore = RegExp(
    r'trip|avg|average|l\s*/\s*100|mpg|rpm|rng\s*avg|رحلة|متوسط',
  );
  static final _ignoreAfter = RegExp(
    r'^\s*(km\s*/\s*h|kph|mph|rpm|%|°|℃|℉|l\s*/\s*100|mpg|am\b|pm\b|min\b|h\b)',
  );
  static final _kmAfter = RegExp(r'^\s*(km|kms|كم)(?![a-z/])');
  static final _miAfter = RegExp(r'^\s*(mi|miles)\b');

  DashboardCandidate? parse(OcrSnapshot snapshot) {
    final tokens = _tokens(snapshot);
    if (tokens.isEmpty) return null;

    final anyMiles = tokens.any((t) => t.miles);
    final km = tokens.where((t) => t.km).toList();
    if (anyMiles && km.isEmpty) return null;

    final usable = tokens.where((t) => !t.miles).toList();

    // Odometer: ODO label, then the largest km value, then the only number
    // of 4 or more digits.
    _Token? odo;
    final labelled =
        usable.where((t) => t.odoLabel && t.value <= maxOdometerKm).toList()
          ..sort((a, b) => b.value.compareTo(a.value));
    if (labelled.isNotEmpty) {
      odo = labelled.first;
    } else {
      final kmTokens =
          usable
              .where((t) => t.km && !t.dteLabel && t.value <= maxOdometerKm)
              .toList()
            ..sort((a, b) => b.value.compareTo(a.value));
      if (kmTokens.isNotEmpty) {
        odo = kmTokens.first;
      } else {
        final big = usable
            .where(
              (t) => t.digits >= 4 && !t.dteLabel && t.value <= maxOdometerKm,
            )
            .toList();
        if (big.length == 1) odo = big.first;
      }
    }
    if (odo == null) return null;

    // D.T.E.: a label, or exactly two km numbers with no label at all.
    int? dte;
    final dteLabelled = usable
        .where((t) => t.dteLabel && !identical(t, odo) && t.value <= maxDteKm)
        .toList();
    if (dteLabelled.isNotEmpty) {
      dte = dteLabelled.first.value;
    } else {
      final kmWhole = usable.where((t) => t.km).toList();
      if (kmWhole.length == 2 && kmWhole.any((t) => identical(t, odo))) {
        final other = kmWhole.firstWhere((t) => !identical(t, odo));
        if (other.value <= maxDteKm && other.value <= odo.value) {
          dte = other.value;
        }
      }
    }
    return DashboardCandidate(odometerKm: odo.value, dteKm: dte);
  }

  List<_Token> _tokens(OcrSnapshot snapshot) {
    final lines = snapshot.lines.toList()
      ..sort((a, b) => a.box.top.compareTo(b.box.top));
    final out = <_Token>[];
    for (var i = 0; i < lines.length; i++) {
      final text = NumberNormalizer.mergeSpaceGroups(
        NumberNormalizer.normalizeLine(lines[i].text),
      );
      final lower = text.toLowerCase();
      final nums = NumberNormalizer.numbers(text);
      for (var n = 0; n < nums.length; n++) {
        final t = nums[n];
        final prevEnd = n == 0 ? 0 : nums[n - 1].end;
        var before = lower.substring(prevEnd, t.start);
        final after = lower.substring(
          t.end,
          n + 1 < nums.length ? nums[n + 1].start : lower.length,
        );
        // Stacked layout: the label sits on the line above the number.
        if (!RegExp(r'[a-z؀-ۿ]').hasMatch(before) && i > 0) {
          final above = lines[i - 1];
          final aboveText = above.text.toLowerCase();
          if (!RegExp(
                r'\d',
              ).hasMatch(NumberNormalizer.normalizeDigits(aboveText)) &&
              (above.box.bottom - lines[i].box.top).abs() <
                  lines[i].box.height * 1.5) {
            before = '$aboveText $before';
          }
        }
        final token = _classify(t, text, lower, before, after);
        if (token != null) out.add(token);
      }
    }
    return out;
  }

  _Token? _classify(
    NumberToken t,
    String text,
    String lower,
    String before,
    String after,
  ) {
    // Whole numbers only: `345.6` (trip) and `2.33` are not odometers.
    final whole = _wholeValue(t.text);
    if (whole == null) return null;

    // Time (12:45) and other punctuation-bound values.
    final prevChar = t.start > 0 ? text[t.start - 1] : '';
    final nextChar = t.end < text.length ? text[t.end] : '';
    bool digitAt(int i) =>
        i >= 0 && i < text.length && RegExp(r'\d').hasMatch(text[i]);
    if ((prevChar == ':' && digitAt(t.start - 2)) ||
        (nextChar == ':' && digitAt(t.end + 1))) {
      return null; // 12:45
    }
    if (_ignoreAfter.hasMatch(after)) return null;
    // `L/100`: the 100 follows a slash.
    if (before.trimRight().endsWith('/')) return null;
    if (_ignoreBefore.hasMatch(before)) return null;

    final km = _kmAfter.hasMatch(after);
    final miles = _miAfter.hasMatch(after) && !km;
    final digits = t.text.replaceAll(RegExp(r'[.,]'), '').length;
    return _Token(
      value: whole,
      digits: digits,
      km: km,
      miles: miles,
      odoLabel: _odoLabel.hasMatch(before),
      dteLabel: _dteLabel.hasMatch(before),
    );
  }

  /// `152,340` and `152.340` (one separator, exactly 3 digits after it) are
  /// grouped thousands; one separator followed by 1–2 digits is a decimal and
  /// not a whole number.
  int? _wholeValue(String text) {
    final seps = RegExp(r'[.,]').allMatches(text).toList();
    if (seps.isEmpty) return int.tryParse(text);
    final groups = text.split(RegExp(r'[.,]'));
    final grouped =
        groups.first.isNotEmpty &&
        groups.first.length <= 3 &&
        groups.skip(1).every((g) => g.length == 3);
    if (!grouped) return null;
    return int.tryParse(groups.join());
  }
}

class _Token {
  const _Token({
    required this.value,
    required this.digits,
    required this.km,
    required this.miles,
    required this.odoLabel,
    required this.dteLabel,
  });

  final int value;
  final int digits;
  final bool km;
  final bool miles;
  final bool odoLabel;
  final bool dteLabel;
}
