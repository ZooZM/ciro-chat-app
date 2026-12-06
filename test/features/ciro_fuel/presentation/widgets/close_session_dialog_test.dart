import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/close_session_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Future<void> open(
    WidgetTester tester,
    List<CloseChoice> results,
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

  testWidgets('confirming Close resolves close', (tester) async {
    final results = <CloseChoice>[];
    await open(tester, results, const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('close-session')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(results, [CloseChoice.close]);
    expect(find.byType(CloseSessionDialog), findsNothing);
  });

  testWidgets('Keep going stays in the session', (tester) async {
    final results = <CloseChoice>[];
    await open(tester, results, const Locale('en'));
    await tester.tap(find.byKey(const ValueKey('keep-going')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(results, [CloseChoice.keepGoing]);
  });

  testWidgets('Cancel session resolves cancelSession and explains itself', (
    tester,
  ) async {
    final results = <CloseChoice>[];
    await open(tester, results, const Locale('en'));
    expect(find.byKey(const ValueKey('cancel-explain')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('cancel-session')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(results, [CloseChoice.cancelSession]);
  });

  for (final locale in kLocales) {
    testWidgets('three actions without overflow (${locale.languageCode})', (
      tester,
    ) async {
      await open(tester, [], locale);
      expect(find.byKey(const ValueKey('keep-going')), findsOneWidget);
      expect(find.byKey(const ValueKey('close-session')), findsOneWidget);
      expect(find.byKey(const ValueKey('cancel-session')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
    });
  }
}
