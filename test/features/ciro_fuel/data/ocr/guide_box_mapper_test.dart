import 'dart:ui';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/guide_box_mapper.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('GuideBox', () {
    test('presets follow R7', () {
      expect(GuideBox.dashboard.widthFraction, 0.86);
      expect(GuideBox.dashboard.heightFraction, 0.34);
      expect(GuideBox.pump.widthFraction, 0.80);
      expect(GuideBox.pump.heightFraction, 0.46);
    });

    test('toRect is centred by default', () {
      final r = GuideBox.dashboard.toRect(const Size(400, 800));
      expect(r.center, const Offset(200, 400));
      expect(r.width, closeTo(344, 1e-9));
      expect(r.height, closeTo(272, 1e-9));
    });
  });

  group('GuideBoxMapper.toBuffer', () {
    const guide = Rect.fromLTRB(20, 100, 340, 300);

    test('rotation 0, preview same shape as the buffer', () {
      final r = GuideBoxMapper.toBuffer(
        guide: const Rect.fromLTRB(40, 20, 240, 100),
        previewSize: const Size(320, 180),
        bufferSize: const Size(640, 360),
        rotationDegrees: 0,
      );
      expect(r, const IntRect(80, 40, 480, 200));
    });

    test('rotation 90, 16:9 buffer in a 9:16 preview', () {
      final r = GuideBoxMapper.toBuffer(
        guide: guide,
        previewSize: const Size(360, 640),
        bufferSize: const Size(1280, 720),
        rotationDegrees: 90,
      );
      expect(r, const IntRect(200, 40, 600, 680));
    });

    test('rotation 90, 4:3 buffer with BoxFit.cover crop', () {
      final r = GuideBoxMapper.toBuffer(
        guide: const Rect.fromLTRB(0, 200, 360, 400),
        previewSize: const Size(360, 800),
        bufferSize: const Size(640, 480),
        rotationDegrees: 90,
      );
      expect(r, const IntRect(160, 96, 320, 384));
    });

    test('rotation 180', () {
      final r = GuideBoxMapper.toBuffer(
        guide: const Rect.fromLTRB(40, 20, 240, 100),
        previewSize: const Size(320, 180),
        bufferSize: const Size(640, 360),
        rotationDegrees: 180,
      );
      // Upright (80,40)-(480,200) mirrored through the buffer centre.
      expect(r, const IntRect(160, 160, 560, 320));
    });

    test('rotation 270', () {
      final r = GuideBoxMapper.toBuffer(
        guide: guide,
        previewSize: const Size(360, 640),
        bufferSize: const Size(1280, 720),
        rotationDegrees: 270,
      );
      // upright (40,200)-(680,600); bx = bw - uy, by = ux.
      expect(r, const IntRect(680, 40, 1080, 680));
    });

    test('negative and large rotations are normalised', () {
      final a = GuideBoxMapper.toBuffer(
        guide: guide,
        previewSize: const Size(360, 640),
        bufferSize: const Size(1280, 720),
        rotationDegrees: -270,
      );
      final b = GuideBoxMapper.toBuffer(
        guide: guide,
        previewSize: const Size(360, 640),
        bufferSize: const Size(1280, 720),
        rotationDegrees: 90,
      );
      expect(a, b);
    });

    test('the result is clamped to the buffer and even-aligned', () {
      final r = GuideBoxMapper.toBuffer(
        guide: const Rect.fromLTRB(-50, 3.3, 1000, 9999),
        previewSize: const Size(360, 640),
        bufferSize: const Size(1280, 720),
        rotationDegrees: 90,
      );
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.top, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(1280));
      expect(r.bottom, lessThanOrEqualTo(720));
      expect(r.left.isEven, isTrue);
      expect(r.top.isEven, isTrue);
      expect(r.width.isEven, isTrue);
      expect(r.height.isEven, isTrue);
    });

    test('odd results are rounded to even', () {
      final r = GuideBoxMapper.toBuffer(
        guide: const Rect.fromLTRB(11, 13, 111, 53),
        previewSize: const Size(100 * 3.3, 60 * 3.3),
        bufferSize: const Size(1000, 600),
        rotationDegrees: 0,
      );
      expect(r.left.isEven && r.top.isEven, isTrue);
      expect(r.width.isEven && r.height.isEven, isTrue);
    });

    test('the dashboard guide maps inside a real-looking 720p frame', () {
      const preview = Size(393, 852);
      final r = GuideBoxMapper.toBuffer(
        guide: GuideBox.dashboard.toRect(preview),
        previewSize: preview,
        bufferSize: const Size(1280, 720),
        rotationDegrees: 90,
      );
      expect(r.width, greaterThan(200));
      expect(r.height, greaterThan(200));
      expect(r.right <= 1280 && r.bottom <= 720, isTrue);
    });
  });
}
