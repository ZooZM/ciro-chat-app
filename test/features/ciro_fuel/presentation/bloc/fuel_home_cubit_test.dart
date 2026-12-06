import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_session_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repo extends Mock implements FuelSessionRepository {}

void main() {
  late _Repo repo;
  final updated = DateTime.utc(2026, 5, 1, 8);

  StartedSession started(SessionStatus s) => StartedSession(
    session: FuelSession(
      id: 'v1',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: s,
      createdAt: updated,
      updatedAt: updated,
    ),
  );

  FuelHomeCubit cubit({Duration since = const Duration(minutes: 5)}) =>
      FuelHomeCubit(repo)..now = () => updated.add(since);

  setUp(() {
    repo = _Repo();
    when(() => repo.restoreActive()).thenAnswer((_) async => right(null));
  });

  test('no session → no banner, loading ends', () async {
    when(() => repo.cachedActive()).thenAnswer((_) async => null);
    final c = cubit();
    await c.load();
    expect(c.state.active, isNull);
    expect(c.state.loading, isFalse);
  });

  test('an open session shows the banner from the cache at once', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit();
    final seen = <FuelHomeState>[];
    c.stream.listen(seen.add);
    await c.load();
    expect(c.state.active?.session.id, 'v1');
    expect(seen.first.active, isNotNull, reason: 'before the server answers');
    expect(seen.first.loading, isTrue);
  });

  test('a session found on the server (B-13) shows the banner', () async {
    var calls = 0;
    when(() => repo.cachedActive()).thenAnswer(
      (_) async => ++calls == 1 ? null : started(SessionStatus.tagScanned),
    );
    final c = cubit();
    await c.load();
    verify(() => repo.restoreActive()).called(1);
    expect(c.state.active, isNotNull);
  });

  for (final s in [
    SessionStatus.accepted,
    SessionStatus.rejected,
    SessionStatus.expired,
    SessionStatus.canceled,
  ]) {
    test('a final session ($s) hides the banner', () async {
      when(() => repo.cachedActive()).thenAnswer((_) async => started(s));
      final c = cubit();
      await c.load();
      expect(c.state.active, isNull);
    });
  }

  test('an open session past 30 minutes hides the banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    final c = cubit(since: const Duration(minutes: 31));
    await c.load();
    expect(c.state.active, isNull);
  });

  test('offline restore keeps the cached banner', () async {
    when(
      () => repo.cachedActive(),
    ).thenAnswer((_) async => started(SessionStatus.pumpDone));
    when(
      () => repo.restoreActive(),
    ).thenAnswer((_) async => left(const FuelFailure(FuelErrorCode.offline)));
    final c = cubit();
    await c.load();
    expect(c.state.active, isNotNull);
    expect(c.state.loading, isFalse);
  });
}
