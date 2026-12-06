import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/start/fuel_qr_scan_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  void Function(String)? detect;
  Widget fakeScanner(BuildContext _, void Function(String) onDetect) {
    detect = onDetect;
    return const ColoredBox(color: Colors.black);
  }

  testWidgets('an invalid payload shows "not a Ciro Fuel car code"', (
    tester,
  ) async {
    await pumpUi(tester, FuelQrScanPage(scannerBuilder: fakeScanner));
    detect!('https://example.com');
    await tester.pump();
    expect(
      find.text(tr(const Locale('en'), 'fuel.start.qr_not_ciro')),
      findsOneWidget,
    );
    // Scanning goes on: a later valid code still works.
    expect(find.byType(FuelQrScanPage), findsOneWidget);
  });

  testWidgets('a valid payload pops with the raw code', (tester) async {
    String? result;
    await pumpUi(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            key: const ValueKey('open'),
            onPressed: () async => result = await context.push<String>('/qr'),
            child: const Text('open'),
          ),
        ),
      ),
      extraRoutes: {'/qr': (_) => FuelQrScanPage(scannerBuilder: fakeScanner)},
    );
    await tester.tap(find.byKey(const ValueKey('open')));
    await tester.pumpAndSettle();
    detect!('ciro-fuel:car:04a23b1c');
    await tester.pumpAndSettle();
    expect(result, 'ciro-fuel:car:04a23b1c');
    expect(find.byType(FuelQrScanPage), findsNothing);
  });

  testWidgets('there is no text input and it lays out in Arabic', (
    tester,
  ) async {
    await pumpUi(
      tester,
      FuelQrScanPage(scannerBuilder: fakeScanner),
      locale: const Locale('ar'),
      textScale: 2,
    );
    expectNoTextInput(tester);
    expectNoOverflow(tester);
    expectNoRawFuelKeys(tester);
  });
}
