import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// T239: the rules of the Ciro Fuel architecture, checked on the source.
void main() {
  final root = Directory('lib/features/ciro_fuel');

  List<File> dartFiles([String sub = '']) => Directory('${root.path}/$sub')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  /// The code of a file: comments removed, so a rule is not tripped by prose.
  String code(File f) => f
      .readAsLinesSync()
      .where((l) => !l.trimLeft().startsWith('//'))
      .join('\n');

  String rel(File f) => f.path;

  List<String> offenders(
    Iterable<File> files,
    bool Function(String code, File f) bad,
  ) => [
    for (final f in files)
      if (bad(code(f), f)) rel(f),
  ];

  test('the feature exists', () {
    expect(root.existsSync(), isTrue);
    expect(dartFiles(), isNotEmpty);
  });

  test('no Image.network, no hard-coded URLs, in the UI', () {
    final ui = dartFiles('presentation');
    expect(
      offenders(ui, (c, _) => c.contains('Image.network(')),
      isEmpty,
      reason: 'Evidence and car photos go through the JWT cache managers.',
    );
    expect(
      offenders(ui, (c, _) => RegExp(r'''['"]https?://''').hasMatch(c)),
      isEmpty,
    );
  });

  test('the UI shows no raw server message', () {
    // FuelFailure.message is for logs only (FR-008).
    final ui = dartFiles('presentation');
    expect(
      offenders(
        ui,
        (c, _) =>
            RegExp(r'\.message\b').hasMatch(c) &&
            RegExp(r'(failure|error|f)\.message\b').hasMatch(c) &&
            !c.contains('debugPrint'),
      ),
      isEmpty,
    );
  });

  test('ML Kit stays in the three OCR files', () {
    const allowed = {
      'data/ocr/ocr_snapshot.dart',
      'data/ocr/ocr_engine.dart',
      'data/ocr/input_image_factory.dart',
    };
    final bad = offenders(
      dartFiles(),
      (c, f) =>
          c.contains('google_mlkit') && !allowed.any((a) => f.path.endsWith(a)),
    );
    expect(bad, isEmpty);
  });

  test('camera is driven only by scan_camera.dart and data/ocr/', () {
    // The screens may draw the preview and name a resolution; nothing else.
    final bad = <String>[];
    for (final f in dartFiles()) {
      if (f.path.contains('/data/ocr/')) continue;
      for (final line in f.readAsLinesSync()) {
        if (!line.contains("package:camera/")) continue;
        final show = RegExp(r'show ([A-Za-z, ]+);').firstMatch(line);
        final names = show == null
            ? <String>{'*'}
            : show.group(1)!.split(',').map((n) => n.trim()).toSet();
        if (!{'CameraPreview', 'ResolutionPreset'}.containsAll(names)) {
          bad.add('${f.path}: $line');
        }
      }
    }
    expect(bad, isEmpty);
    // The one shared camera lives in core.
    expect(File('lib/core/services/scan_camera.dart').existsSync(), isTrue);
  });

  test('nfc_manager is used only by nfc_car_tag_reader.dart', () {
    final bad = offenders(
      dartFiles(),
      (c, f) =>
          c.contains('package:nfc_manager') &&
          !f.path.endsWith('data/devices/nfc_car_tag_reader.dart'),
    );
    expect(bad, isEmpty);
  });

  test('domain imports only dart:, equatable, fpdart and itself', () {
    final bad = <String>[];
    for (final f in dartFiles('domain')) {
      final isRepository = f.path.contains('/domain/repositories/');
      for (final line in f.readAsLinesSync()) {
        final m = RegExp(r'''^import\s+['"]([^'"]+)['"]''').firstMatch(line);
        if (m == null) continue;
        final uri = m.group(1)!;
        final ok =
            uri.startsWith('dart:') ||
            uri == 'package:equatable/equatable.dart' ||
            (isRepository && uri == 'package:fpdart/fpdart.dart') ||
            // `FuelFailure` is a core `Failure` (equatable only).
            uri.endsWith('core/error/failures.dart') ||
            (!uri.startsWith('package:') &&
                !uri.contains('/data/') &&
                !uri.contains('/presentation/') &&
                !uri.contains('core/'));
        if (!ok) bad.add('${f.path}: $uri');
      }
    }
    expect(bad, isEmpty);
  });

  test('domain code does not import data or presentation', () {
    final bad = offenders(
      dartFiles('domain'),
      (c, _) =>
          RegExp(r'''import ['"][^'"]*/(data|presentation)/''').hasMatch(c),
    );
    expect(bad, isEmpty);
  });
}
