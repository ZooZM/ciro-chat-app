import 'dart:ui' show Size;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'raw_frame.dart';

/// Crop bytes → `InputImage.fromBytes` with the metadata ML Kit needs.
class InputImageFactory {
  const InputImageFactory._();

  /// [rotationDegrees] is the clockwise turn that makes the crop upright
  /// (used by Android; ML Kit ignores it on iOS, so iOS crops are rotated
  /// beforehand and passed with 0).
  static InputImage fromCrop(RawFrame crop, {required int rotationDegrees}) {
    final normalised = ((rotationDegrees % 360) + 360) % 360;
    return InputImage.fromBytes(
      bytes: crop.bytes,
      metadata: InputImageMetadata(
        size: Size(crop.width.toDouble(), crop.height.toDouble()),
        rotation:
            InputImageRotationValue.fromRawValue(normalised) ??
            InputImageRotation.rotation0deg,
        format: crop.format == FrameFormat.nv21
            ? InputImageFormat.nv21
            : InputImageFormat.bgra8888,
        bytesPerRow: crop.bytesPerRow,
      ),
    );
  }
}
