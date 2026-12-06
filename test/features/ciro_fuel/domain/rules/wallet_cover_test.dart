import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/wallet_cover.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 60 L × 2.33 = 139.80 SAR = 13,980 halalas.
  test('at, above and below a full tank', () {
    expect(coversFullTank(13980, 60000, 2330), isTrue);
    expect(coversFullTank(20000, 60000, 2330), isTrue);
    expect(coversFullTank(13979, 60000, 2330), isFalse);
    expect(coversFullTank(0, 60000, 2330), isFalse);
  });
}
