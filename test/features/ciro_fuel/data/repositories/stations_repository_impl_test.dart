import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/stations_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repo_test_harness.dart';

void main() {
  late RepoHarness h;
  late StationsRepositoryImpl repo;

  setUp(() async {
    h = await RepoHarness.create();
    repo = StationsRepositoryImpl(h.stations, h.local);
  });
  tearDown(() => h.dispose());

  FuelErrorCode codeOf(dynamic either) =>
      (either.match((f) => f, (_) => throw StateError('expected a failure'))
              as FuelFailure)
          .code;

  const pricesBody = {
    'id': 'fuel_prices',
    'gasoline_91': 2.18,
    'gasoline_95': 2.33,
    'gasoline_98': 2.7,
    'diesel': 1.66,
    'kerosene': 1.04,
    'updatedAt': '2026-05-01T00:00:00.000Z',
  };

  test('stations flow network → cache → stream', () async {
    h.adapter.on('GET /stations', page([stationJson()]));
    final emitted = <int>[];
    final sub = repo.watchStations().listen((l) => emitted.add(l.length));
    await until(() => emitted.isNotEmpty);
    expect(emitted.last, 0);
    await repo.refreshStations();
    await until(() => emitted.last == 1);
    expect(emitted.last, 1);
    await sub.cancel();
  });

  test('prices flow network → cache → stream, in integers', () async {
    h.adapter.on('GET /fuel-prices', Reply.ok(pricesBody));
    final emitted = <int?>[];
    final sub = repo.watchPrices().listen(
      (p) => emitted.add(p?.priceMilli[FuelType.gasoline95]),
    );
    await until(() => emitted.isNotEmpty);
    expect(emitted.last, isNull);
    await repo.refreshPrices();
    await until(() => emitted.last == 2330);
    expect(emitted.last, 2330);
    await sub.cancel();
  });

  test('offline serves the cache with lastSyncedAt', () async {
    h.adapter.on('GET /fuel-prices', Reply.ok(pricesBody));
    await repo.refreshPrices();
    expect(await repo.lastSyncedAt('prices'), isNotNull);
    h.adapter.on('GET /fuel-prices', Reply.offline());
    expect(codeOf(await repo.refreshPrices()), FuelErrorCode.offline);
    expect((await repo.watchPrices().first)!.priceMilli[FuelType.diesel], 1660);
  });

  test('500, 404 or 503 on /fuel-prices → pricesUnavailable', () async {
    h.adapter.on(
      'GET /fuel-prices',
      Reply.error(500, 'An unexpected error occurred'),
    );
    expect(codeOf(await repo.refreshPrices()), FuelErrorCode.pricesUnavailable);
    h.adapter.on(
      'GET /fuel-prices',
      Reply.error(404, 'x', code: 'FUEL_PRICES_UNAVAILABLE'),
    );
    expect(codeOf(await repo.refreshPrices()), FuelErrorCode.pricesUnavailable);
    h.adapter.on(
      'GET /fuel-prices',
      Reply.error(503, 'Fuel prices are unavailable'),
    );
    expect(codeOf(await repo.refreshPrices()), FuelErrorCode.pricesUnavailable);
  });

  test('404 on a station → notFound; data: null → notFound', () async {
    h.adapter.on('GET /stations/x', Reply.error(404, 'Station not found'));
    expect(codeOf(await repo.getStation('x')), FuelErrorCode.notFound);
    h.adapter.on('GET /stations/y', Reply.ok(null));
    expect(codeOf(await repo.getStation('y')), FuelErrorCode.notFound);
  });

  test('a station is cached after it is fetched', () async {
    h.adapter.on('GET /stations/st1', Reply.ok(stationJson()));
    expect((await repo.getStation('st1')).isRight(), isTrue);
    h.adapter.routes.clear();
    expect((await repo.getStation('st1')).isRight(), isTrue);
  });
}
