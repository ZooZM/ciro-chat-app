import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

export '../../family_allowance/presentation/ui_test_helpers.dart'
    show initUiTests, kLocales, pumpUi, stub, tr, expectNoOverflow, expectDirection;

/// A raw `fuel.` key on screen means a missing string.
void expectNoRawFuelKeys(WidgetTester tester) {
  final raw = find.byWidgetPredicate(
    (w) => w is Text && (w.data ?? '').startsWith('fuel.'),
  );
  expect(
    raw,
    findsNothing,
    reason: 'untranslated: ${tester.widgetList<Text>(raw).map((t) => t.data)}',
  );
}

/// No text field of any kind: the driver never types a reading.
void expectNoTextInput(WidgetTester tester) {
  expect(find.byType(TextField), findsNothing);
  expect(find.byType(TextFormField), findsNothing);
  expect(find.byType(EditableText), findsNothing);
}
