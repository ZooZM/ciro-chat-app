import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/session_expired_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  for (final locale in kLocales) {
    testWidgets(
      'expired view says the session ended (${locale.languageCode})',
      (tester) async {
        var again = 0, home = 0;
        await pumpUi(
          tester,
          SessionExpiredView(onStartAgain: () => again++, onHome: () => home++),
          locale: locale,
          textScale: 2,
          scaffold: true,
        );
        expect(
          find.text(tr(locale, 'fuel.session.expired_title')),
          findsOneWidget,
        );
        expect(
          find.text(tr(locale, 'fuel.session.expired_body')),
          findsOneWidget,
        );
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);

        await tester.tap(find.byKey(const ValueKey('start-again')));
        await tester.tap(find.byKey(const ValueKey('expired-home')));
        expect((again, home), (1, 1));
      },
    );
  }
}
