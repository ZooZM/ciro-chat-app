import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_engine.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_tag_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capture_test_helpers.dart';

void main() {
  test('percentile uses the nearest rank and handles empty input', () {
    expect(percentile(const [], 0.9), 0);
    expect(percentile(const [5], 0.9), 5);
    expect(percentile([for (var i = 1; i <= 10; i++) i], 0.5), 6);
    expect(percentile([for (var i = 1; i <= 10; i++) i], 0.9), 10);
  });

  test('Export before any lock says nothing was locked', () async {
    final c = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags(null),
    );
    await c.export();
    expect(c.state.error, contains('nothing locked'));
    expect(c.state.exportedTo, isNull);
    await c.close();
  });

  test('Read tag shows the UID, or says nothing was read', () async {
    final c = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags('04A1B2C3'),
    );
    await c.readTag();
    expect(c.state.tagId, '04A1B2C3');
    expect(c.state.readingTag, isFalse);
    await c.close();
    final none = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags(null),
    );
    await none.readTag();
    expect(none.state.tagId, 'no tag read');
    await none.close();
  });
}

class _FakeTags implements CarTagReader {
  _FakeTags(this.id);

  final String? id;

  @override
  Future<TagAvailability> availability() async => TagAvailability.enabled;

  @override
  Future<String?> readTagId() async => id;

  @override
  Future<void> stop() async {}
}
