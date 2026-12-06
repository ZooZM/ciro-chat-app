import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_engine.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart';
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
    final c = SmartCameraLabCubit(mockCamera(CallLog()), OcrEngineFactory());
    await c.export();
    expect(c.state.error, contains('nothing locked'));
    expect(c.state.exportedTo, isNull);
    await c.close();
  });
}
