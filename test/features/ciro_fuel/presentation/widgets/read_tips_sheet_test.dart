import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/read_tips_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Widget sheet({
    int attempts = 1,
    TipsStep step = TipsStep.dashboard,
    bool canAskOwner = false,
    VoidCallback? onRescan,
  }) => ReadTipsSheet(
    attempts: attempts,
    step: step,
    canAskOwner: canAskOwner,
    onRescan: onRescan ?? () {},
    onAskOwner: () {},
    onSkip: step == TipsStep.dashboard ? () {} : null,
  );

  testWidgets('after one attempt: tips and Rescan, no skip', (tester) async {
    var rescans = 0;
    await pumpUi(tester, sheet(onRescan: () => rescans++), scaffold: true);
    expect(
      find.text(tr(const Locale('en'), 'fuel.tips.closer')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('rescan')));
    expect(rescans, 1);
    expect(find.byKey(const ValueKey('skip')), findsNothing);
    expect(
      find.text(tr(const Locale('en'), 'fuel.tips.cant_read_title')),
      findsNothing,
    );
    expectNoTextInput(tester);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('after three attempts: "Can\'t read"', (tester) async {
    await pumpUi(tester, sheet(attempts: 3), scaffold: true);
    expect(
      find.text(tr(const Locale('en'), 'fuel.tips.cant_read_title')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('skip')), findsOneWidget);
  });

  testWidgets('the pump variant has no skip and says to pay another way', (
    tester,
  ) async {
    await pumpUi(
      tester,
      sheet(attempts: 3, step: TipsStep.pump, canAskOwner: true),
      scaffold: true,
    );
    expect(find.byKey(const ValueKey('skip')), findsNothing);
    expect(find.byKey(const ValueKey('ask-owner')), findsNothing);
    expect(find.byKey(const ValueKey('pump-other-way')), findsOneWidget);
  });

  testWidgets('canAskOwner false hides the ask buttons', (tester) async {
    await pumpUi(tester, sheet(attempts: 3), scaffold: true);
    expect(find.byKey(const ValueKey('ask-owner')), findsNothing);
    await pumpUi(tester, sheet(attempts: 3, canAskOwner: true), scaffold: true);
    expect(find.byKey(const ValueKey('ask-owner')), findsOneWidget);
  });

  for (final locale in kLocales) {
    for (final step in TipsStep.values) {
      testWidgets('no text input; lays out in ${locale.languageCode} ($step)', (
        tester,
      ) async {
        await pumpUi(
          tester,
          sheet(attempts: 3, step: step, canAskOwner: true),
          locale: locale,
          textScale: 2,
          width: 320,
          scaffold: true,
        );
        expectNoTextInput(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
        expectNoRawFuelKeys(tester);
      });
    }
  }
}
