import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:camera/camera.dart' show CameraImage;
import 'package:flutter/foundation.dart';

import '../../../../core/services/scan_camera.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/services/guide_box.dart';
import 'frame_cropper.dart';
import 'frame_gate.dart';
import 'guide_box_mapper.dart';
import 'input_image_factory.dart';
import 'ocr_engine.dart';
import 'ocr_snapshot.dart';
import 'raw_frame.dart';
import 'reading_stabilizer.dart';

/// Three recognizer errors in a row end the scan (smart-camera §3 step 8).
class OcrUnavailable implements Exception {
  const OcrUnavailable([this.cause]);

  final Object? cause;

  @override
  String toString() => 'OcrUnavailable($cause)';
}

/// The evidence file of a locked frame.
class PipelineEvidence {
  const PipelineEvidence(this.file, this.capturedAt);

  final File file;
  final DateTime capturedAt;
}

/// One update from the pipeline: changed field states, or the lock.
class PipelineUpdate<C> {
  const PipelineUpdate({
    required this.fields,
    this.locked,
    this.ocrRaw,
    this.evidence,
    this.snapshot,
  });

  final Map<ScanField, ScanFieldState> fields;
  final C? locked;

  /// The locked frame's recognised text, at most 4,000 characters.
  final String? ocrRaw;
  final PipelineEvidence? evidence;

  /// The locked frame's recognised lines (the lab page exports them).
  final OcrSnapshot? snapshot;
}

/// Per-frame numbers for the lab page (T107).
class FrameStats {
  const FrameStats({
    required this.processed,
    required this.dropped,
    required this.uiMicros,
    required this.ocrMillis,
  });

  final int processed;
  final int dropped;

  /// UI-isolate work for the last accepted frame: gate, crop, ring copy.
  final int uiMicros;

  /// Recognizer latency for the last accepted frame.
  final int ocrMillis;
}

typedef EvidenceWriter =
    Future<File> Function(
      RawFrame frame,
      int rotationDegrees,
      String sessionId,
      String step,
    );

/// camera frames → gate → crop (+ full-frame copy) → recognizer → box filter →
/// parser → stabilizer → [PipelineUpdate] (contracts/smart-camera.md §3).
class MeterScanPipeline<C> {
  MeterScanPipeline({
    required FrameSource source,
    required OcrEngine Function() engineFactory,
    required C? Function(OcrSnapshot) parse,
    required ReadingStabilizer<C> stabilizer,
    required EvidenceWriter writeEvidence,
    FrameGate? gate,
    bool preRotateCrops = false,
    this.maxConsecutiveErrors = 3,
    DateTime Function()? clock,
  }) : _source = source,
       _engineFactory = engineFactory,
       _parse = parse,
       _stabilizer = stabilizer,
       _writeEvidence = writeEvidence,
       _gate = gate ?? FrameGate(),
       _preRotate = preRotateCrops,
       _now = clock ?? DateTime.now;

  final FrameSource _source;
  final OcrEngine Function() _engineFactory;
  final C? Function(OcrSnapshot) _parse;
  final ReadingStabilizer<C> _stabilizer;
  final EvidenceWriter _writeEvidence;
  final FrameGate _gate;
  final bool _preRotate;
  final int maxConsecutiveErrors;
  final DateTime Function() _now;

  final _stats = StreamController<FrameStats>.broadcast();

  StreamController<PipelineUpdate<C>>? _out;
  StreamSubscription<CameraImage>? _sub;
  OcrEngine? _engine;
  bool _finished = true;
  int _consecutiveErrors = 0;
  int _processed = 0;
  int _dropped = 0;

  /// Frame statistics, for the lab page.
  Stream<FrameStats> get stats => _stats.stream;

  /// Starts one scan. The stream ends after the lock (or with an error).
  Stream<PipelineUpdate<C>> start({
    required GuideBox box,
    required Size previewSize,
    required String sessionId,
    required String step,
  }) {
    _teardownSync();
    _finished = false;
    _consecutiveErrors = 0;
    _processed = 0;
    _dropped = 0;
    _stabilizer.reset();
    _gate.reset();
    _engine = _engineFactory();
    final out = StreamController<PipelineUpdate<C>>(onCancel: stop);
    _out = out;
    _sub = _source.frames().listen(
      (image) => _onFrame(image, box, previewSize, sessionId, step),
      onError: (Object e, StackTrace st) => _fail(e, st),
    );
    return out.stream;
  }

  int _rotationFor(RawFrame raw) =>
      // A landscape buffer under a portrait UI must be turned by the sensor
      // orientation (R7); a portrait buffer is already upright.
      raw.width > raw.height ? _source.sensorOrientation : 0;

  void _onFrame(
    CameraImage image,
    GuideBox box,
    Size previewSize,
    String sessionId,
    String step,
  ) {
    if (_finished) return;
    if (!_gate.tryAcquire()) {
      _dropped++;
      return;
    }
    final sw = Stopwatch()..start();
    final RawFrame full;
    RawFrame crop;
    final int rotation;
    try {
      final raw = RawFrame.fromCameraImage(image);
      rotation = _rotationFor(raw);
      final rect = GuideBoxMapper.toBuffer(
        guide: box.toRect(previewSize),
        previewSize: previewSize,
        bufferSize: Size(raw.width.toDouble(), raw.height.toDouble()),
        rotationDegrees: rotation,
      );
      crop = FrameCropper.crop(raw, rect);
      // The plugin reuses its buffers after this callback returns, so the
      // frame the evidence photo comes from is copied now.
      full = FrameCropper.copy(raw);
      if (_preRotate && crop.format == FrameFormat.bgra8888) {
        crop = FrameCropper.rotateBgra(crop, rotation);
      }
    } catch (e, st) {
      _gate.release();
      debugPrint('[MeterScanPipeline] frame skipped: $e');
      _countError(e, st);
      return;
    }
    final uiMicros = sw.elapsedMicroseconds;
    unawaited(_process(crop, full, rotation, uiMicros, sessionId, step));
  }

  Future<void> _process(
    RawFrame crop,
    RawFrame full,
    int rotation,
    int uiMicros,
    String sessionId,
    String step,
  ) async {
    final engine = _engine;
    if (engine == null || _finished) {
      _gate.release();
      return;
    }
    final ocrWatch = Stopwatch()..start();
    OcrSnapshot snapshot;
    try {
      snapshot = await engine.recognize(
        InputImageFactory.fromCrop(
          crop,
          rotationDegrees: _preRotate ? 0 : rotation,
        ),
      );
      _consecutiveErrors = 0;
    } catch (e, st) {
      _gate.release();
      debugPrint('[MeterScanPipeline] recognizer error: $e');
      _countError(e, st);
      return;
    }
    if (_finished) {
      _gate.release();
      return;
    }
    // Boxes are in the upright crop's own pixels (ML Kit applies rotation).
    final turned = !_preRotate && (rotation == 90 || rotation == 270);
    final w = turned ? crop.height : crop.width;
    final h = turned ? crop.width : crop.height;
    final inside = snapshot.within(IntRect(0, 0, w, h));

    final step0 = _stabilizer.add(_parse(inside));
    _processed++;
    _stats.add(
      FrameStats(
        processed: _processed,
        dropped: _dropped,
        uiMicros: uiMicros,
        ocrMillis: ocrWatch.elapsedMilliseconds,
      ),
    );

    final locked = step0.locked;
    if (locked != null) {
      await _onLock(step0, locked, inside, full, rotation, sessionId, step);
    } else if (step0.changed) {
      _out?.add(PipelineUpdate<C>(fields: step0.fields));
    }
    _gate.release();
  }

  Future<void> _onLock(
    StabilizerStep<C> step,
    C locked,
    OcrSnapshot snapshot,
    RawFrame full,
    int rotation,
    String sessionId,
    String stepName,
  ) async {
    final out = _out;
    if (out == null) return;
    // 1. Stop the camera stream. Later frames are dropped by `_finished`.
    _finished = true;
    await _sub?.cancel();
    _sub = null;
    // 2. The evidence photo is the frame that completed the lock: the third
    //    equal frame. The gate keeps one frame in flight, so no newer frame
    //    can overtake it.
    try {
      final file = await _writeEvidence(full, rotation, sessionId, stepName);
      final text = snapshot.text;
      final ocrRaw = text.length > 4000 ? text.substring(0, 4000) : text;
      out.add(
        PipelineUpdate<C>(
          fields: step.fields,
          locked: locked,
          ocrRaw: ocrRaw,
          evidence: PipelineEvidence(file, _now()),
          snapshot: snapshot,
        ),
      );
    } catch (e, st) {
      out.addError(e, st);
    }
    await _closeOut();
  }

  void _countError(Object e, StackTrace st) {
    _consecutiveErrors++;
    if (_consecutiveErrors >= maxConsecutiveErrors) {
      _fail(OcrUnavailable(e), st);
    }
  }

  void _fail(Object e, StackTrace st) {
    if (_finished) return;
    _finished = true;
    _out?.addError(e, st);
    unawaited(_closeOut());
  }

  Future<void> _closeOut() async {
    final out = _out;
    _out = null;
    await _closeEngine();
    if (out != null && !out.isClosed) await out.close();
  }

  Future<void> _closeEngine() async {
    final engine = _engine;
    _engine = null;
    try {
      await engine?.close();
    } catch (e) {
      debugPrint('[MeterScanPipeline] engine close: $e');
    }
  }

  void _teardownSync() {
    _finished = true;
    unawaited(_sub?.cancel());
    _sub = null;
  }

  /// Cancels everything, closes the engine, deletes no files.
  Future<void> stop() async {
    _finished = true;
    final sub = _sub;
    _sub = null;
    await sub?.cancel();
    final out = _out;
    _out = null;
    await _closeEngine();
    if (out != null && !out.isClosed) {
      unawaited(out.close());
    }
    _gate.reset();
  }

  Future<void> dispose() async {
    await stop();
    await _stats.close();
  }

  @visibleForTesting
  int get consecutiveErrors => _consecutiveErrors;
}
