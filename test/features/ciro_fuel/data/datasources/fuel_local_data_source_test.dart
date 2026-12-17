import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late FuelLocalDataSource ds;
  late Directory tmp;
  late int cacheCleared;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('fuel_local_test');
    cacheCleared = 0;
    ds = FuelLocalDataSource.withOpener(
      () => openDatabase(inMemoryDatabasePath, version: 1, onCreate: (db, _) => FuelLocalDataSource.createSchema(db)),
      clearEvidenceCache: () async => cacheCleared++,
      tempDir: () async => tmp,
    );
  });

  tearDown(() async {
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  Map<String, Object?> carRow(String id) => {
        'id': id,
        'relation': 'owner',
        'owner_id': 'o1',
        'brand': 'Toyota',
        'model': 'Camry',
        'license_plate': 'ABC1234',
        'vehicle_category': 'sedan',
        'lifetime_km': 1,
        'is_active': 1,
        'has_tag': 1,
        'driver_ids': '[]',
        'updated_at': '2026-12-01T00:00:00.000Z',
        'synced_at': 1,
      };

  Map<String, Object?> sessionRow(String id) => {
        'id': id,
        'car_json': '{}',
        'station_json': '{}',
        'status': 'nfc-scanned',
        'server_updated_at': '2026-12-01T00:00:00.000Z',
        'started_by_owner': 0,
        'saved_at': 1,
      };

  test('v1 creates every table and index', () async {
    await ds.read(FuelTable.cars);
    final db = await openDatabase(inMemoryDatabasePath, version: 1, onCreate: (db, _) => FuelLocalDataSource.createSchema(db));
    final names = (await db.rawQuery("SELECT name FROM sqlite_master WHERE type IN ('table','index')"))
        .map((r) => r['name'])
        .toSet();
    for (final t in [
      'fuel_cars', 'fuel_prices', 'fuel_stations', 'fuel_transactions', 'fuel_invitations',
      'fuel_people', 'fuel_active_session', 'fuel_sync_meta',
      'idx_fuel_cars_relation', 'idx_fuel_tx_owner_created', 'idx_fuel_tx_verification',
    ]) {
      expect(names, contains(t));
    }
  });

  test('a table can be written and read', () async {
    await ds.upsert(FuelTable.cars, [carRow('c1'), carRow('c2')]);
    final rows = await ds.read(FuelTable.cars, orderBy: 'id');
    expect(rows.map((r) => r['id']), ['c1', 'c2']);
  });

  test('the change stream emits the table that was written', () async {
    final seen = <FuelTable>[];
    final sub = ds.changes.listen(seen.add);
    await ds.upsert(FuelTable.cars, [carRow('c1')]);
    await ds.delete(FuelTable.cars);
    await Future<void>.delayed(Duration.zero);
    expect(seen, [FuelTable.cars, FuelTable.cars]);
    await sub.cancel();
  });

  test('fuel_sync_meta gives lastSyncedAt', () async {
    expect(await ds.lastSyncedAt('cars'), isNull);
    final at = DateTime.fromMillisecondsSinceEpoch(1700000000000);
    await ds.markSynced('cars', at: at);
    expect(await ds.lastSyncedAt('cars'), at);
  });

  test('fuel_active_session holds at most one row', () async {
    await ds.saveActiveSession(sessionRow('s1'));
    await ds.saveActiveSession(sessionRow('s2'));
    final rows = await ds.read(FuelTable.activeSession);
    expect(rows, hasLength(1));
    expect(rows.first['id'], 's2');
    await ds.clearActiveSession();
    expect(await ds.readActiveSession(), isNull);
  });

  test('replace swaps rows in one go', () async {
    await ds.upsert(FuelTable.cars, [carRow('c1'), carRow('c2')]);
    await ds.replace(FuelTable.cars, [carRow('c3')]);
    expect((await ds.read(FuelTable.cars)).map((r) => r['id']), ['c3']);
  });

  group('clearAll', () {
    test('empties every table, the evidence folder and the evidence cache', () async {
      await ds.upsert(FuelTable.cars, [carRow('c1')]);
      await ds.saveActiveSession(sessionRow('s1'));
      await ds.markSynced('cars');
      final folder = Directory('${tmp.path}/${FuelLocalDataSource.evidenceFolder}')..createSync();
      File('${folder.path}/a.jpg').writeAsBytesSync([1, 2, 3]);

      await ds.clearAll();

      for (final t in FuelTable.values) {
        expect(await ds.read(t), isEmpty, reason: t.name);
      }
      expect(await ds.lastSyncedAt('cars'), isNull);
      expect(folder.existsSync(), isFalse);
      expect(cacheCleared, 1);
    });

    test('emits each table once and keeps the stream open', () async {
      final seen = <FuelTable>[];
      final sub = ds.changes.listen(seen.add);
      await ds.clearAll();
      await Future<void>.delayed(Duration.zero);
      expect(seen.toSet(), FuelTable.values.toSet());
      expect(seen, hasLength(FuelTable.values.length));

      seen.clear();
      await ds.upsert(FuelTable.cars, [carRow('c9')]);
      await Future<void>.delayed(Duration.zero);
      expect(seen, [FuelTable.cars], reason: 'the stream still delivers after clearAll');
      await sub.cancel();
    });
  });

  group('fuel_prefs (FR-002 home side)', () {
    test('a pref is written, read back, and emptied by clearAll', () async {
      expect(await ds.readPref('fuel_home_side'), isNull);
      await ds.writePref('fuel_home_side', 'driver');
      await ds.writePref('fuel_home_side', 'owner');
      expect(await ds.readPref('fuel_home_side'), 'owner');
      await ds.clearAll();
      expect(await ds.readPref('fuel_home_side'), isNull);
    });

    test('upgrading from v2 adds the table', () async {
      // Its own file: the shared in-memory database already has v3.
      final db = await openDatabase('${tmp.path}/v2.db');
      await db.execute('CREATE TABLE fuel_active_session (id TEXT PRIMARY KEY)');
      await FuelLocalDataSource.upgradeSchema(db, 2, 3);
      await db.insert('fuel_prefs', {'key': 'k', 'value': 'v'});
      expect(await db.query('fuel_prefs'), hasLength(1));
      await db.close();
    });
  });

  test('upgrading from v3 adds fuel_cars.tag_suffix (FR-069)', () async {
    final db = await openDatabase('${tmp.path}/v3.db');
    await db.execute(
      'CREATE TABLE fuel_cars (id TEXT PRIMARY KEY, has_tag INTEGER NOT NULL)',
    );
    await FuelLocalDataSource.upgradeSchema(db, 3, 4);
    await db.insert('fuel_cars', {'id': 'c1', 'has_tag': 1, 'tag_suffix': 'E6F7'});
    expect((await db.query('fuel_cars')).single['tag_suffix'], 'E6F7');
    await db.close();
  });

  test('a new database has fuel_cars.tag_suffix', () async {
    final db = await openDatabase('${tmp.path}/v4.db');
    await FuelLocalDataSource.createSchema(db);
    final cols = await db.rawQuery('PRAGMA table_info(fuel_cars)');
    expect(cols.map((c) => c['name']), contains('tag_suffix'));
    await db.close();
  });
}
