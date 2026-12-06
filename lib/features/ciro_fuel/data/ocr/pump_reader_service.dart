import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/services/pump_reader.dart';
import '../../domain/services/guide_box.dart';
import 'pump_text_parser.dart';
import 'evidence_writer.dart';
import 'frame_gate.dart';
import 'meter_scan_pipeline.dart';
import 'ocr_engine.dart';
import 'reading_stabilizer.dart';

/// Liters, unit price and total from the pump display, on [MeterScanPipeline].
@Injectable(as: PumpReader)
class PumpReaderService implements PumpReader {
  PumpReaderService(this._camera, this._engines);

  final ScanCamera _camera;
  final OcrEngineFactory _engines;

  /// Test seams.
  @visibleForTesting
  EvidenceWriter? evidenceWriter;
  @visibleForTesting
  FrameGate? gate;
  @visibleForTesting
  bool? preRotateCrops;

  MeterScanPipeline<PumpCandidate>? _pipeline;

  @override
  Stream<ScanProgress<PumpReading>> start(
    GuideBox box, {
    required Size previewSize,
    required String sessionId,
  }) async* {
    await stop();
    final pipeline = MeterScanPipeline<PumpCandidate>(
      source: _camera,
      engineFactory: _engines.create,
      parse: const PumpTextParser().parse,
      stabilizer: ReadingStabilizer.pump(),
      writeEvidence: evidenceWriter ?? defaultEvidenceWriter,
      gate: gate,
      preRotateCrops:
          preRotateCrops ?? defaultTargetPlatform == TargetPlatform.iOS,
    );
    _pipeline = pipeline;
    await for (final u in pipeline.start(
      box: box,
      previewSize: previewSize,
      sessionId: sessionId,
      step: 'pump',
    )) {
      final locked = u.locked;
      if (locked == null) {
        yield ScanProgress<PumpReading>(fields: u.fields);
        continue;
      }
      final evidence = u.evidence!;
      final ocrRaw = u.ocrRaw ?? '';
      yield ScanProgress<PumpReading>(
        fields: u.fields,
        locked: PumpReading(
          litersMl: locked.litersMl,
          litersDecimals: locked.litersDecimals,
          unitPriceMilli: locked.unitPriceMilli,
          totalHalalas: locked.totalHalalas,
          ocrRaw: ocrRaw,
        ),
        evidence: EvidencePhoto(
          filePath: evidence.file.path,
          ocrRaw: ocrRaw,
          capturedAt: evidence.capturedAt,
        ),
      );
    }
  }

  @override
  Future<void> stop() async {
    final p = _pipeline;
    _pipeline = null;
    await p?.stop();
  }
}
