import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'raw_frame.dart';

/// Turns the third locked frame into the evidence JPEG (R10): upright, long
/// side at most 1,600 px, quality 85, no EXIF. Conversion and encoding run in
/// [Isolate.run], never on the UI isolate.
class EvidenceEncoder {
  const EvidenceEncoder({this.maxLongSide = 1600, this.quality = 85});

  final int maxLongSide;
  final int quality;

  /// Writes `<baseDir>/fuel_evidence/<sessionId>_<step>_<ms>.jpg` and returns
  /// the file. [rotationDegrees] is the clockwise turn that makes the frame
  /// upright (R7).
  Future<File> encode(
    RawFrame frame, {
    required int rotationDegrees,
    required Directory baseDir,
    required String sessionId,
    required String step,
    DateTime? now,
  }) async {
    final long = maxLongSide;
    final q = quality;
    final bytes = await Isolate.run(
      () => _encode(frame, rotationDegrees, long, q),
    );
    final dir = Directory('${baseDir.path}/fuel_evidence');
    await dir.create(recursive: true);
    final ms = (now ?? DateTime.now()).millisecondsSinceEpoch;
    final file = File('${dir.path}/${sessionId}_${step}_$ms.jpg');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}

Uint8List _encode(RawFrame frame, int rotation, int maxLongSide, int quality) {
  var image = _toRgb(frame);
  final rot = ((rotation % 360) + 360) % 360;
  if (rot != 0) image = img.copyRotate(image, angle: rot);
  final long = math.max(image.width, image.height);
  if (long > maxLongSide) {
    final scale = maxLongSide / long;
    image = img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }
  // package:image writes a plain JFIF JPEG: no EXIF segment.
  return Uint8List.fromList(img.encodeJpg(image, quality: quality));
}

int _clamp(num v) => v < 0 ? 0 : (v > 255 ? 255 : v.round());

img.Image _toRgb(RawFrame f) {
  final out = img.Image(width: f.width, height: f.height);
  switch (f.format) {
    case FrameFormat.bgra8888:
      for (var y = 0; y < f.height; y++) {
        var i = y * f.bytesPerRow;
        for (var x = 0; x < f.width; x++) {
          out.setPixelRgb(x, y, f.bytes[i + 2], f.bytes[i + 1], f.bytes[i]);
          i += 4;
        }
      }
    case FrameFormat.nv21:
      final vuStart = f.bytesPerRow * f.height;
      for (var y = 0; y < f.height; y++) {
        final yRow = y * f.bytesPerRow;
        final vuRow = vuStart + (y >> 1) * f.bytesPerRow;
        for (var x = 0; x < f.width; x++) {
          final yy = f.bytes[yRow + x];
          final vu = vuRow + (x & ~1);
          final v = f.bytes[vu] - 128;
          final u = f.bytes[vu + 1] - 128;
          out.setPixelRgb(
            x,
            y,
            _clamp(yy + 1.402 * v),
            _clamp(yy - 0.344136 * u - 0.714136 * v),
            _clamp(yy + 1.772 * u),
          );
        }
      }
  }
  return out;
}
