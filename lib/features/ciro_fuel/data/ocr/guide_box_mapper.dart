import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import 'ocr_snapshot.dart';

/// Maps the guide box (preview pixels) to the camera buffer (R7).
///
/// The preview shows the buffer rotated clockwise by [rotationDegrees] so it
/// is upright, scaled with `BoxFit.cover` and centred in the preview widget.
/// This inverts that, and clamps and aligns the result.
class GuideBoxMapper {
  const GuideBoxMapper._();

  /// [guide] and [previewSize] are in logical pixels of the preview widget.
  /// [bufferSize] is the raw buffer (width × height before rotation).
  /// The result is even-aligned (left, top, width and height are even) so an
  /// NV21 crop keeps its chroma pairs intact.
  static IntRect toBuffer({
    required Rect guide,
    required Size previewSize,
    required Size bufferSize,
    required int rotationDegrees,
  }) {
    final rot = ((rotationDegrees % 360) + 360) % 360;
    assert(rot % 90 == 0, 'rotation must be a multiple of 90');
    final bw = bufferSize.width;
    final bh = bufferSize.height;
    final swap = rot == 90 || rot == 270;
    final uw = swap ? bh : bw;
    final uh = swap ? bw : bh;

    final scale = math.max(
      previewSize.width / uw,
      previewSize.height / uh,
    ); // cover
    final offX = (previewSize.width - uw * scale) / 2;
    final offY = (previewSize.height - uh * scale) / 2;

    final ul = (guide.left - offX) / scale;
    final ut = (guide.top - offY) / scale;
    final ur = (guide.right - offX) / scale;
    final ub = (guide.bottom - offY) / scale;

    double l, t, r, b;
    switch (rot) {
      case 90: // upright (ux, uy) = (bh - by, bx)
        l = ut;
        r = ub;
        t = bh - ur;
        b = bh - ul;
      case 180:
        l = bw - ur;
        r = bw - ul;
        t = bh - ub;
        b = bh - ut;
      case 270: // upright (ux, uy) = (by, bw - bx)
        l = bw - ub;
        r = bw - ut;
        t = ul;
        b = ur;
      default:
        l = ul;
        r = ur;
        t = ut;
        b = ub;
    }

    var left = _even(l.floor().clamp(0, bw.toInt()));
    var top = _even(t.floor().clamp(0, bh.toInt()));
    final right = r.ceil().clamp(0, bw.toInt());
    final bottom = b.ceil().clamp(0, bh.toInt());
    var width = _even(right - left);
    var height = _even(bottom - top);
    // Keep the crop inside the buffer after rounding down to even sizes.
    if (left + width > bw) width = _even(bw.toInt() - left);
    if (top + height > bh) height = _even(bh.toInt() - top);
    if (width < 2) {
      width = 2;
      left = math.min(left, _even(bw.toInt() - 2));
    }
    if (height < 2) {
      height = 2;
      top = math.min(top, _even(bh.toInt() - 2));
    }
    return IntRect.fromLTWH(left, top, width, height);
  }

  static int _even(int v) => v - (v % 2);
}
