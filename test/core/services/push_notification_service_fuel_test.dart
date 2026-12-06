import 'dart:async';
import 'dart:convert';

import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart'
    show AppRouterName, fuelRouteFor;
import 'package:ciro_chat_app/core/services/push_notification_service.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/realtime/fuel_event_bus.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_transactions_repository.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockDio extends Mock implements DioClient {}

class _MockTransactions extends Mock implements FuelTransactionsRepository {}

class _MockCars extends Mock implements CarsRepository {}

void main() {
  group('isFuelType', () {
    test('matches fuel.* only', () {
      expect(
        PushNotificationService.isFuelType('fuel.payment_completed'),
        isTrue,
      );
      expect(
        PushNotificationService.isFuelType('fuel.session_rejected'),
        isTrue,
      );
      expect(
        PushNotificationService.isFuelType('allowance.requestCreated'),
        isFalse,
      );
      expect(PushNotificationService.isFuelType('fuelish'), isFalse);
      expect(PushNotificationService.isFuelType(null), isFalse);
    });
  });

  group('tap routing', () {
    test('paid and failed open the transaction', () {
      for (final type in ['fuel.payment_completed', 'fuel.payment_failed']) {
        expect(
          fuelRouteFor({'type': type, 'transactionId': 'tx-1'}),
          '/wallet/fuel/transactions/tx-1',
        );
      }
    });

    test('a rejection opens the reasons page', () {
      expect(
        fuelRouteFor({
          'type': 'fuel.session_rejected',
          'verificationId': 'v-9',
        }),
        '/wallet/fuel/rejections/v-9',
      );
    });

    test('ids are encoded', () {
      expect(
        fuelRouteFor({
          'type': 'fuel.payment_completed',
          'transactionId': 'a/b',
        }),
        '/wallet/fuel/transactions/a%2Fb',
      );
    });

    test('a push with no id lands on Fuel home', () {
      expect(
        fuelRouteFor({'type': 'fuel.payment_completed'}),
        AppRouterName.fuelHome,
      );
      expect(
        fuelRouteFor({'type': 'fuel.session_rejected', 'verificationId': ''}),
        AppRouterName.fuelHome,
      );
    });

    test('requests land on Fuel home until the request page exists (T226)', () {
      for (final type in ['fuel.skip_requested', 'fuel.pump_entry_requested']) {
        expect(
          fuelRouteFor({'type': type, 'requestId': 'r1'}),
          AppRouterName.fuelHome,
        );
      }
    });
  });

  group('foreground message', () {
    late FuelEventBus bus;
    late _MockTransactions transactions;
    late _MockCars cars;
    late PushNotificationService service;
    late List<({String? title, String? body, String? payload})> shown;
    var fired = 0;
    StreamSubscription<void>? sub;

    setUp(() async {
      await getIt.reset();
      bus = FuelEventBus();
      transactions = _MockTransactions();
      cars = _MockCars();
      getIt
        ..registerSingleton<FuelEventBus>(bus)
        ..registerSingleton<FuelTransactionsRepository>(transactions)
        ..registerSingleton<CarsRepository>(cars);
      fired = 0;
      sub = bus.changed.listen((_) => fired++);
      shown = [];
      service = PushNotificationService(_MockDio())
        ..showLocal = (id, title, body, details, {payload}) async {
          shown.add((title: title, body: body, payload: payload));
        };
    });

    tearDown(() async {
      await sub?.cancel();
      await getIt.reset();
    });

    RemoteMessage push(
      Map<String, dynamic> data, {
      bool withNotification = true,
    }) => RemoteMessage(
      data: data,
      notification: withNotification
          ? const RemoteNotification(title: 'Fuel paid', body: 'Sara fueled')
          : null,
    );

    test(
      'fires the event bus and shows a local banner with the payload',
      () async {
        service.handleForegroundMessage(
          push({
            'type': 'fuel.payment_completed',
            'transactionId': 'tx-1',
            'carId': 'c1',
          }),
        );
        await Future<void>.delayed(Duration.zero);
        expect(fired, 1);
        expect(shown, hasLength(1));
        expect(shown.single.title, 'Fuel paid');
        expect(shown.single.payload, startsWith('fuel:'));
        final decoded = jsonDecode(shown.single.payload!.substring(5)) as Map;
        expect(decoded['transactionId'], 'tx-1');
      },
    );

    test(
      'still refreshes when the message has no notification block',
      () async {
        service.handleForegroundMessage(
          push({
            'type': 'fuel.session_rejected',
            'verificationId': 'v1',
          }, withNotification: false),
        );
        await Future<void>.delayed(Duration.zero);
        expect(fired, 1);
        expect(shown, isEmpty);
      },
    );

    test('never writes to the cache from the payload', () async {
      service.handleForegroundMessage(
        push({
          'type': 'fuel.payment_completed',
          'transactionId': 'tx-1',
          'amountHalalas': '8982',
          'litersMl': '41200',
        }),
      );
      await Future<void>.delayed(Duration.zero);
      verifyZeroInteractions(transactions);
      verifyZeroInteractions(cars);
    });

    test('other pushes do not fire the fuel bus', () async {
      service.handleForegroundMessage(
        push({'type': 'message'}, withNotification: false),
      );
      await Future<void>.delayed(Duration.zero);
      expect(fired, 0);
    });
  });
}
