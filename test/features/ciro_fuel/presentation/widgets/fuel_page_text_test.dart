import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_page_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<TextStyle?> labelStyle(WidgetTester tester, Locale locale) async {
    TextStyle? style;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (outer) => Localizations.override(
            context: outer,
            locale: locale,
            child: FuelPageText(
              child: Builder(
                builder: (context) {
                  style = Theme.of(context).textTheme.labelLarge;
                  return const SizedBox();
                },
              ),
            ),
          ),
        ),
      ),
    );
    return style;
  }

  testWidgets('Arabic button labels have letter spacing 0', (tester) async {
    final ar = await labelStyle(tester, const Locale('ar'));
    expect(ar?.letterSpacing, 0);
  });

  testWidgets('English keeps the Material spacing', (tester) async {
    final en = await labelStyle(tester, const Locale('en'));
    expect(en?.letterSpacing, isNot(0));
  });
}
