import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'evidence_encoder.dart';
import 'raw_frame.dart';

/// Writes the evidence JPEG under the app's temporary directory (R10).
Future<File> defaultEvidenceWriter(
  RawFrame frame,
  int rotationDegrees,
  String sessionId,
  String step,
) async {
  final tmp = await getTemporaryDirectory();
  return const EvidenceEncoder().encode(
    frame,
    rotationDegrees: rotationDegrees,
    baseDir: tmp,
    sessionId: sessionId,
    step: step,
  );
}
