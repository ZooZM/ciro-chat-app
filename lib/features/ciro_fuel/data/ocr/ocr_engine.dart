import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:injectable/injectable.dart';

import 'ocr_snapshot.dart';

/// Seam between the scan pipeline and ML Kit, so reader tests can replay
/// recorded snapshots (contracts/smart-camera.md §8).
abstract class OcrEngine {
  Future<OcrSnapshot> recognize(InputImage image);

  Future<void> close();
}

class MlKitOcrEngine implements OcrEngine {
  MlKitOcrEngine()
    : _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  final TextRecognizer _recognizer;

  @override
  Future<OcrSnapshot> recognize(InputImage image) async =>
      OcrSnapshot.fromRecognizedText(await _recognizer.processImage(image));

  @override
  Future<void> close() => _recognizer.close();
}

/// A fresh engine per scan: nothing leaks between steps (smart-camera §3).
@lazySingleton
class OcrEngineFactory {
  OcrEngine create() => MlKitOcrEngine();
}
