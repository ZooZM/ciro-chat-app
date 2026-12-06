import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/close_session_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Future<void> open(
    WidgetTester tester,
    List<bool> results,
    Locale locale,
  ) async {
    await pumpUi(
      tester,
      Builder(
        builder: (context) => Center(
          child: TextButton(
            key: const ValueKey('open'),
            onPressed: () async =>
                results.add(await showCloseSessionDialog(context)),
            child: const Text('open'),
          ),
        ),
      ),
      locale: locale,
      scaffold: true,
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  for (final locale in kLocales) {
    testWidgets('the close wording shows (${locale.languageCode})', (
      tester,
    ) async {
      await open(tester, [], locale);
      expect(find.text(tr(locale, 'fuel.session.close_title')), findsOneWidget);
      expect(find.text(tr(locale, 'fuel.session.close_body')), findsOneWidget);
      expectNoRawFuelKeys(tester);
    });
  }

  testWidgets('confirming Close resolves true', (tester) async {
    final results = <bool>[];
    await open(tester, results, const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('close-session')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(results, [true]);
    expect(find.byType(CloseSessionDialog), findsNothing);
  });

  testWidgets('cancelling stays in the session (false)', (tester) async {
    final results = <bool>[];
    await open(tester, results, const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('keep-going')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(results, [false]);
  });
}
