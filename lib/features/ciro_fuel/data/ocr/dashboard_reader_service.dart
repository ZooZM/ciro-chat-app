import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/scan_progress.dart';
import '../../domain/services/dashboard_reader.dart';
import '../../domain/services/guide_box.dart';
import '../../domain/services/qr_image_reader.dart';
import 'dashboard_text_parser.dart';
import 'evidence_writer.dart';
import 'frame_gate.dart';
import 'meter_scan_pipeline.dart';
import 'ocr_engine.dart';
import 'reading_stabilizer.dart';

/// Odometer and D.T.E. from the camera, on [MeterScanPipeline].
@Injectable(as: DashboardReader)
class DashboardReaderService implements DashboardReader {
  DashboardReaderService(this._camera, this._engines, this._qr);

  final ScanCamera _camera;
  final OcrEngineFactory _engines;
  final QrImageReader _qr;

  /// Test seams.
  @visibleForTesting
  EvidenceWriter? evidenceWriter;
  @visibleForTesting
  FrameGate? gate;
  @visibleForTesting
  bool? preRotateCrops;

  MeterScanPipeline<DashboardCandidate>? _pipeline;

  @override
  Stream<ScanProgress<DashboardReading>> start(
    GuideBox box, {
    required Size previewSize,
    required bool readQr,
    required String sessionId,
    required String step,
  }) async* {
    await stop();
    final pipeline = MeterScanPipeline<DashboardCandidate>(
      source: _camera,
      engineFactory: _engines.create,
      parse: const DashboardTextParser().parse,
      stabilizer: ReadingStabilizer.dashboard(),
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
      step: step,
    )) {
      final locked = u.locked;
      if (locked == null) {
        yield ScanProgress<DashboardReading>(fields: u.fields);
        continue;
      }
      final evidence = u.evidence!;
      String? qrValue;
      if (readQr) {
        try {
          qrValue = await _qr.readQr(evidence.file.path);
        } catch (e) {
          debugPrint('[DashboardReader] QR read failed: $e');
        }
      }
      final ocrRaw = u.ocrRaw ?? '';
      yield ScanProgress<DashboardReading>(
        fields: u.fields,
        locked: DashboardReading(
          odometerKm: locked.odometerKm,
          dteKm: locked.dteKm,
          qrValue: qrValue,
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
