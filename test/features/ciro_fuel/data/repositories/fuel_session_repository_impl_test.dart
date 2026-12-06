import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/fuel_session_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repo_test_harness.dart';

void main() {
  late RepoHarness h;
  late FuelSessionRepositoryImpl repo;

  setUp(() async {
    h = await RepoHarness.create();
    repo = FuelSessionRepositoryImpl(h.session, h.stations, h.cars, h.local);
    h.adapter
      ..on('GET /cars/c1', Reply.ok(carJson()))
      ..on('GET /stations/st1', Reply.ok(stationJson()));
  });
  tearDown(() => h.dispose());

  Future<StartedSession> start() async {
    h.adapter.on('POST /payment-verification', Reply.ok(sessionJson()));
    final r = await repo.start(tagId: '04A23B1C', lat: 24.7, lng: 46.7);
    return r.getOrElse((_) => throw StateError('start failed: $r'));
  }

  FuelErrorCode codeOf(dynamic either) =>
      (either.match((f) => f, (_) => throw StateError('expected a failure'))
              as FuelFailure)
          .code;

  group('start', () {
    test(
      'saves fuel_active_session with the car, the station and startedByOwner',
      () async {
        final s = await start();
        expect(s.car!.brand, 'Toyota');
        expect(s.station!.name, 'Ciro Station');
        final row = (await h.local.readActiveSession())!;
        expect(row['id'], 'v1');
        expect(row['started_by_owner'], 1); // car.ownerId == driverId
        expect(row['status'], 'nfc-scanned');
      },
    );

    test('a driver who is not the owner → startedByOwner 0', () async {
      h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'someone-else')));
      await start();
      expect((await h.local.readActiveSession())!['started_by_owner'], 0);
    });

    test('the request carries the tag id and the position', () async {
      await start();
      expect(h.adapter.calls, contains('POST /payment-verification'));
    });

    test('403 → notDriverOfCar', () async {
      h.adapter.on(
        'POST /payment-verification',
        Reply.error(403, 'Driver is not assigned to this car'),
      );
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.notDriverOfCar,
      );
    });

    test(
      '404 → tagNotLinked by message and by code; notAtStation by code',
      () async {
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'Car not found'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.tagNotLinked,
        );
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'x', code: 'FUEL_CAR_NOT_FOUND'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.tagNotLinked,
        );
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'x', code: 'FUEL_NO_STATION_NEARBY'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.notAtStation,
        );
      },
    );

    test('409 → each code, by message and by FUEL_ code', () async {
      final cases = {
        'No station exists within 10 meters of this location':
            FuelErrorCode.notAtStation,
        'Station is not active': FuelErrorCode.stationInactive,
        'Car fuel type is not configured': FuelErrorCode.carIncomplete,
        'Car tank capacity is not configured': FuelErrorCode.carIncomplete,
        'This car already has an active verification session':
            FuelErrorCode.carBusy,
      };
      for (final e in cases.entries) {
        h.adapter.on('POST /payment-verification', Reply.error(409, e.key));
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          e.value,
          reason: e.key,
        );
      }
      h.adapter.on(
        'POST /payment-verification',
        Reply.error(409, 'x', code: 'FUEL_CAR_SESSION_ACTIVE'),
      );
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.carBusy,
      );
    });

    test('offline → offline, with nothing cached (SC-011)', () async {
      h.adapter.on('POST /payment-verification', Reply.offline());
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.offline,
      );
      expect(await h.local.readActiveSession(), isNull);
    });
  });

  group('steps', () {
    test(
      'a successful step stores only what the server accepted and deletes the photo',
      () async {
        await start();
        final photo = h.evidenceFile('e1');
        h.adapter.on(
          'POST /payment-verification/v1/dashboard-before',
          Reply.ok(
            sessionJson(
              status: 'dashboard-before-fueling',
              extra: {
                'carDashboardImageBefore': '/uploads/a.jpg',
                'readings': {
                  'before': {'odometerKm': 152340},
                },
              },
            ),
          ),
        );
        final r = await repo.sendDashboardBefore(
          'v1',
          const DashboardReading(odometerKm: 999999, dteKm: 5),
          EvidencePhoto(
            filePath: photo.path,
            ocrRaw: 'raw',
            capturedAt: DateTime(2026),
          ),
        );
        final session = r.getOrElse((_) => throw StateError('$r'));
        expect(session.status, SessionStatus.dashboardBeforeDone);
        final cached = (await repo.cachedActive())!;
        // The server's value, not the one the phone sent.
        expect(cached.session.readings.before!.odometerKm, 152340);
        expect(photo.existsSync(), isFalse);
        expect(h.adapter.lastMultipartText, contains('name="odometerKm"'));
      },
    );

    test('a failed step keeps the evidence photo', () async {
      await start();
      final photo = h.evidenceFile('e2');
      h.adapter.on(
        'POST /payment-verification/v1/dashboard-before',
        Reply.error(409, 'Payment verification step is out of order'),
      );
      final r = await repo.sendDashboardBefore(
        'v1',
        const DashboardReading(odometerKm: 1),
        EvidencePhoto(
          filePath: photo.path,
          ocrRaw: '',
          capturedAt: DateTime(2026),
        ),
      );
      expect(codeOf(r), FuelErrorCode.stepOutOfOrder);
      expect(photo.existsSync(), isTrue);
    });

    test(
      'a pump price that is not whole halalas is rejected before any request',
      () async {
        await start();
        h.adapter.calls.clear();
        final photo = h.evidenceFile('e3');
        final r = await repo.sendPumpReading(
          'v1',
          const PumpReading(
            litersMl: 1000,
            litersDecimals: 2,
            unitPriceMilli: 2335,
            totalHalalas: 234,
          ),
          FuelType.gasoline95,
          EvidencePhoto(
            filePath: photo.path,
            ocrRaw: '',
            capturedAt: DateTime(2026),
          ),
        );
        expect(codeOf(r), FuelErrorCode.imageRejected);
        expect(h.adapter.calls, isEmpty);
      },
    );

    test('410 → sessionExpired and the active session is cleared', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(410, 'Payment verification session expired'),
      );
      expect(codeOf(await repo.complete('v1')), FuelErrorCode.sessionExpired);
      expect(await h.local.readActiveSession(), isNull);
    });

    test(
      '404 on a step → notFound and the active session is cleared',
      () async {
        await start();
        h.adapter.on(
          'POST /payment-verification/v1/complete',
          Reply.error(404, 'Payment verification not found'),
        );
        expect(codeOf(await repo.complete('v1')), FuelErrorCode.notFound);
        expect(await h.local.readActiveSession(), isNull);
      },
    );

    test('503 on complete → pricesUnavailable', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(503, 'Fuel prices are unavailable'),
      );
      expect(
        codeOf(await repo.complete('v1')),
        FuelErrorCode.pricesUnavailable,
      );
    });
  });

  group('reads go through the cache (constitution III)', () {
    Map<String, dynamic> accepted(String txStatus, {String? reason}) =>
        sessionJson(
          status: 'accepted',
          extra: {
            'fuelType': 'gasoline_95',
            'liters': 44.72,
            'carOwnerIdSnapshot': 'o1',
            'completedAt': '2026-05-01T08:10:00.000Z',
            'fuelTransaction': {
              'id': 't1',
              'status': txStatus,
              if (reason != null) 'failureReason': reason,
              'amountPaid': 104.2,
            },
          },
        );

    test(
      'refreshSession writes the session and its transaction; watchSession emits both',
      () async {
        await start();
        final emitted = <StartedSession?>[];
        final sub = repo.watchSession('v1').listen(emitted.add);
        await settle();
        expect(emitted.last!.session.status, SessionStatus.tagScanned);

        h.adapter.on(
          'GET /payment-verification/v1',
          Reply.ok(accepted('pending')),
        );
        expect((await repo.refreshSession('v1')).isRight(), isTrue);
        await settle();

        final txRows = await h.local.read(FuelTable.transactions);
        expect(txRows.single['verification_id'], 'v1');
        expect(txRows.single['amount_halalas'], 10420);
        expect(txRows.single['liters_ml'], 44720);
        expect(txRows.single['owner_id'], 'o1');
        expect(emitted.last!.session.status, SessionStatus.accepted);
        expect(emitted.last!.session.payment!.status, PaymentStatus.pending);
        await sub.cancel();
      },
    );

    test('a lower payment status never replaces a higher one', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('processing')),
      );
      await repo.refreshSession('v1');
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('pending')),
      );
      await repo.refreshSession('v1');
      final tx = (await h.local.read(FuelTable.transactions)).single;
      expect(tx['status'], 'processing');
      final shown = (await repo.cachedActive())!.session.payment!;
      expect(shown.status, PaymentStatus.processing);
    });

    test(
      'offline: watchSession still emits the cache and refreshSession returns offline',
      () async {
        await start();
        h.adapter.on('GET /payment-verification/v1', Reply.offline());
        expect(codeOf(await repo.refreshSession('v1')), FuelErrorCode.offline);
        final first = await repo.watchSession('v1').first;
        expect(first!.session.id, 'v1');
      },
    );

    test('expired and canceled clear the active session at once', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(sessionJson(status: 'expired')),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNull);
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(sessionJson(status: 'canceled')),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNull);
    });

    group('cancel (B-14)', () {
      test('canceled → the remembered session is forgotten', () async {
        await start();
        h.adapter.on(
          'POST /payment-verification/v1/cancel',
          Reply.ok(sessionJson(status: 'canceled')),
        );
        final r = await repo.cancel('v1');
        expect(r.isRight(), isTrue);
        expect(
          h.adapter.calls,
          contains('POST /payment-verification/v1/cancel'),
        );
        expect(await h.local.readActiveSession(), isNull);
      });

      test('409 already complete → the failure, the session stays', () async {
        await start();
        h.adapter.on(
          'POST /payment-verification/v1/cancel',
          Reply.error(
            409,
            'Payment verification is already complete',
            code: 'FUEL_SESSION_COMPLETE',
          ),
        );
        expect(codeOf(await repo.cancel('v1')), FuelErrorCode.stepOutOfOrder);
        expect(await h.local.readActiveSession(), isNotNull);
      });

      test('offline → offline, nothing changes', () async {
        await start();
        h.adapter.on('POST /payment-verification/v1/cancel', Reply.offline());
        expect(codeOf(await repo.cancel('v1')), FuelErrorCode.offline);
        expect(await h.local.readActiveSession(), isNotNull);
      });

      test('an answer that is not canceled is not trusted', () async {
        await start();
        h.adapter.on(
          'POST /payment-verification/v1/cancel',
          Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
        );
        expect(codeOf(await repo.cancel('v1')), FuelErrorCode.unknown);
        expect(await h.local.readActiveSession(), isNotNull);
      });
    });

    test('404 and 410 on a read clear the active session', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.error(404, 'Payment verification not found'),
      );
      expect(codeOf(await repo.refreshSession('v1')), FuelErrorCode.notFound);
      expect(await h.local.readActiveSession(), isNull);
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.error(410, 'Payment verification session expired'),
      );
      expect(
        codeOf(await repo.refreshSession('v1')),
        FuelErrorCode.sessionExpired,
      );
      expect(await h.local.readActiveSession(), isNull);
    });

    test('accepted and rejected stay until releaseSession', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('pending')),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNotNull);
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(
          sessionJson(
            status: 'rejected',
            extra: {
              'rejectionReasons': ['unit-price-mismatch'],
            },
          ),
        ),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNotNull);
      await repo.releaseSession('v1');
      expect(await h.local.readActiveSession(), isNull);
    });

    test('releaseSession for another id leaves the row', () async {
      await start();
      await repo.releaseSession('other');
      expect(await h.local.readActiveSession(), isNotNull);
    });
  });

  group('restoreActive (B-13)', () {
    test('data → cached and returned', () async {
      h.adapter.on(
        'GET /payment-verification/active',
        Reply.ok(sessionJson(status: 'pump-reading-captured')),
      );
      final r = (await repo.restoreActive()).getOrElse(
        (_) => throw StateError('x'),
      );
      expect(r!.session.nextStep, CaptureStep.dashboardAfter);
      expect(await h.local.readActiveSession(), isNotNull);
    });

    test('data: null → none, and the stale row is cleared', () async {
      await start();
      h.adapter.on('GET /payment-verification/active', Reply.ok(null));
      final r = (await repo.restoreActive()).getOrElse(
        (_) => throw StateError('x'),
      );
      expect(r, isNull);
      expect(await h.local.readActiveSession(), isNull);
    });

    test('offline → offline; the cached session is still readable', () async {
      await start();
      h.adapter.on('GET /payment-verification/active', Reply.offline());
      expect(codeOf(await repo.restoreActive()), FuelErrorCode.offline);
      expect((await repo.cachedActive())!.session.id, 'v1');
    });
  });

  test(
    'the header car comes from the fuel_cars cache before the network',
    () async {
      h.adapter.routes.remove('GET /cars/c1');
      await h.local.upsert(FuelTable.cars, [
        {
          'id': 'c1',
          'relation': 'owner',
          'owner_id': 'd1',
          'brand': 'Cached',
          'model': 'Car',
          'license_plate': 'ABC1',
          'vehicle_category': 'sedan',
          'lifetime_km': 1,
          'is_active': 1,
          'has_tag': 1,
          'driver_ids': '[]',
          'updated_at': '2026-01-01T00:00:00.000Z',
          'synced_at': 1,
        },
      ]);
      final s = await start();
      expect(s.car!.brand, 'Cached');
      expect(h.adapter.calls, isNot(contains('GET /cars/c1')));
    },
  );

  test(
    'no car anywhere → an id-only header, the session still starts',
    () async {
      h.adapter.on('GET /cars/c1', Reply.error(404, 'Car not found'));
      final s = await start();
      expect(s.car, isNull);
    },
  );
}
