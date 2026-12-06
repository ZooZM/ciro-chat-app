import 'dart:typed_data';

import 'package:camera/camera.dart';

enum FrameFormat { nv21, bgra8888 }

/// A camera frame (or a crop of it) as plain bytes, free of plugin types so
/// the cropping and conversion code stays pure and isolate-ready.
///
/// * [FrameFormat.nv21]: `bytesPerRow` bytes per row for the Y plane
///   (`height` rows), followed by `height / 2` interleaved VU rows with the
///   same stride.
/// * [FrameFormat.bgra8888]: one plane, `bytesPerRow` bytes per row.
class RawFrame {
  const RawFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.bytesPerRow,
    required this.format,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int bytesPerRow;
  final FrameFormat format;

  /// Reads a `CameraImage`. NV21 arrives as one plane on Android. A device
  /// that ignores the requested format and gives three YUV420 planes is
  /// converted to NV21 here, so the rest of the pipeline sees one layout.
  factory RawFrame.fromCameraImage(CameraImage image) {
    if (image.format.group == ImageFormatGroup.bgra8888) {
      final p = image.planes.first;
      return RawFrame(
        bytes: p.bytes,
        width: image.width,
        height: image.height,
        bytesPerRow: p.bytesPerRow,
        format: FrameFormat.bgra8888,
      );
    }
    if (image.planes.length == 1) {
      return RawFrame(
        bytes: image.planes.first.bytes,
        width: image.width,
        height: image.height,
        bytesPerRow: image.planes.first.bytesPerRow,
        format: FrameFormat.nv21,
      );
    }
    return yuv420ToNv21(
      width: image.width,
      height: image.height,
      y: image.planes[0].bytes,
      yRowStride: image.planes[0].bytesPerRow,
      u: image.planes[1].bytes,
      v: image.planes[2].bytes,
      uvRowStride: image.planes[1].bytesPerRow,
      uvPixelStride: image.planes[1].bytesPerPixel ?? 1,
    );
  }

  /// Interleaves separate U and V planes into NV21 (tight stride).
  static RawFrame yuv420ToNv21({
    required int width,
    required int height,
    required Uint8List y,
    required int yRowStride,
    required Uint8List u,
    required Uint8List v,
    required int uvRowStride,
    required int uvPixelStride,
  }) {
    final out = Uint8List(width * height * 3 ~/ 2);
    for (var row = 0; row < height; row++) {
      out.setRange(row * width, row * width + width, y, row * yRowStride);
    }
    var o = width * height;
    for (var row = 0; row < height ~/ 2; row++) {
      for (var col = 0; col < width ~/ 2; col++) {
        final i = row * uvRowStride + col * uvPixelStride;
        out[o++] = v[i];
        out[o++] = u[i];
      }
    }
    return RawFrame(
      bytes: out,
      width: width,
      height: height,
      bytesPerRow: width,
      format: FrameFormat.nv21,
    );
  }
}
