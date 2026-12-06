import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/dashboard_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/pump_text_parser.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/reading_stabilizer.dart';
import 'package:flutter_test/flutter_test.dart';

/// OCR evaluation (T108). Reads the sets exported by the lab page, one folder
/// per sample:
///
/// ```text
/// fixtures/eval/<name>/ocr.json       OcrSnapshot.toJson()
/// fixtures/eval/<name>/expected.json  {"kind": "dashboard"|"pump", "expected": {...}}
/// fixtures/eval/<name>/frame.jpg      (kept for the human, not read here)
/// ```
///
/// Each snapshot is replayed three times through the parser and the stabilizer
/// (a still frame is what the lab exports), and the lock rate and accuracy are
/// printed. The test is skipped when the folder holds no samples.
void main() {
  final dir = Directory('test/features/ciro_fuel/data/ocr/fixtures/eval');
  final samples = dir.existsSync()
      ? (dir
            .listSync()
            .whereType<Directory>()
            .where(
              (d) =>
                  File('${d.path}/ocr.json').existsSync() &&
                  File('${d.path}/expected.json').existsSync(),
            )
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path)))
      : <Directory>[];

  test(
    'real samples: lock rate and accuracy',
    () {
      var total = 0, locked = 0, correct = 0;
      final misses = <String>[];
      for (final d in samples) {
        final snap = OcrSnapshot.fromJson(
          jsonDecode(File('${d.path}/ocr.json').readAsStringSync())
              as Map<String, dynamic>,
        );
        final meta =
            jsonDecode(File('${d.path}/expected.json').readAsStringSync())
                as Map<String, dynamic>;
        final expected = meta['expected'] as Map<String, dynamic>?;
        final name = d.uri.pathSegments.where((s) => s.isNotEmpty).last;
        total++;
        Map<String, dynamic>? got;
        if (meta['kind'] == 'pump') {
          final st = ReadingStabilizer.pump();
          final c = PumpTextParser().parse(snap);
          for (var i = 0; i < 3; i++) {
            final r = st.add(c).locked;
            if (r != null) {
              got = {
                'litersMl': r.litersMl,
                'unitPriceMilli': r.unitPriceMilli,
                'totalHalalas': r.totalHalalas,
              };
            }
          }
        } else {
          final st = ReadingStabilizer.dashboard();
          final c = DashboardTextParser().parse(snap);
          for (var i = 0; i < 3; i++) {
            final r = st.add(c).locked;
            if (r != null) {
              got = {'odometerKm': r.odometerKm, 'dteKm': r.dteKm};
            }
          }
        }
        if (got != null) locked++;
        final ok = expected == null
            ? got == null
            : got != null &&
                  expected.entries.every((e) => got![e.key] == e.value);
        if (ok) {
          correct++;
        } else {
          misses.add('$name: expected $expected, got $got');
        }
      }
      // ignore: avoid_print
      print(
        'OCR eval: $total samples, lock rate '
        '${(100 * locked / total).toStringAsFixed(1)} %, accuracy '
        '${(100 * correct / total).toStringAsFixed(1)} %',
      );
      // ignore: avoid_print
      for (final m in misses) {
        print('  miss  $m');
      }
      expect(correct, greaterThanOrEqualTo(0));
    },
    skip: samples.isEmpty
        ? 'no samples in fixtures/eval/ (export them from the lab page, T109)'
        : false,
  );
}
