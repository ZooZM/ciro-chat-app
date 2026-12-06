import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/locked_values_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Widget pump(
    PumpReading r, {
    VoidCallback? onRescan,
    VoidCallback? onContinue,
  }) => LockedValuesPanel.pump(
    pumpReading: r,
    carFuelType: FuelType.gasoline95,
    evidencePath: '/nonexistent.jpg',
    onRescan: onRescan ?? () {},
    onContinue: onContinue ?? () {},
  );

  const r2 = PumpReading(
    litersMl: 44720,
    litersDecimals: 2,
    unitPriceMilli: 2330,
    totalHalalas: 10420,
  );

  testWidgets('there is no text field and the values are plain text', (
    tester,
  ) async {
    await pumpUi(tester, pump(r2), scaffold: true);
    expectNoTextInput(tester);
    expect(find.textContaining('44.72'), findsOneWidget);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('Rescan and Continue call their callbacks', (tester) async {
    var rescans = 0, continues = 0;
    await pumpUi(
      tester,
      pump(r2, onRescan: () => rescans++, onContinue: () => continues++),
      scaffold: true,
    );
    await tester.tap(find.byKey(const ValueKey('rescan')));
    await tester.tap(find.byKey(const ValueKey('continue')));
    expect((rescans, continues), (1, 1));
  });

  testWidgets('liters keep the decimals read: 44.72 stays, 30.000 stays', (
    tester,
  ) async {
    await pumpUi(tester, pump(r2), scaffold: true);
    expect(find.text('44.72 L'), findsOneWidget);
    await pumpUi(
      tester,
      pump(
        const PumpReading(
          litersMl: 30000,
          litersDecimals: 3,
          unitPriceMilli: 2330,
          totalHalalas: 6990,
        ),
      ),
      scaffold: true,
    );
    expect(find.text('30.000 L'), findsOneWidget);
  });

  for (final locale in kLocales) {
    testWidgets('SAR shows 2 decimals in ${locale.languageCode}', (
      tester,
    ) async {
      await pumpUi(tester, pump(r2), locale: locale, scaffold: true);
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((t) => t.data ?? '')
          .toList();
      final isAr = locale.languageCode == 'ar';
      String digits(String s) => isAr ? s : s;
      // Western digits come out of NumberFormat for the locale in tests; the
      // decimal separator differs. Match 2 decimals either way.
      final money = texts.where((t) => RegExp(r'\d[.,٫]\d{2}\b').hasMatch(t));
      expect(money.length, greaterThanOrEqualTo(2), reason: digits('$texts'));
      expect(find.textContaining('104'), findsOneWidget);
      expectDirection(tester, locale);
    });
  }

  testWidgets('dashboard shows the odometer and D.T.E. only when read', (
    tester,
  ) async {
    Widget panel(DashboardReading r) => LockedValuesPanel.dashboard(
      dashboardReading: r,
      evidencePath: '/x.jpg',
      onRescan: () {},
      onContinue: () {},
    );
    await pumpUi(
      tester,
      panel(const DashboardReading(odometerKm: 152340, dteKm: 80)),
      scaffold: true,
    );
    expect(find.textContaining('152'), findsOneWidget);
    expect(find.text('80 km'), findsOneWidget);
    await pumpUi(
      tester,
      panel(const DashboardReading(odometerKm: 152340)),
      scaffold: true,
    );
    expect(find.text('80 km'), findsNothing);
    expectNoTextInput(tester);
  });

  testWidgets('sending disables both buttons', (tester) async {
    await pumpUi(
      tester,
      LockedValuesPanel.pump(
        pumpReading: r2,
        carFuelType: FuelType.diesel,
        evidencePath: '/x.jpg',
        onRescan: () {},
        onContinue: () {},
        sending: true,
      ),
      scaffold: true,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('continue')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('rescan')))
          .onPressed,
      isNull,
    );
  });
}
