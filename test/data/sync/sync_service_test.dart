import 'dart:async';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart' as local_sync;
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/data/sync/sync_trigger.dart';

class _FakeConnectivity implements ConnectivityChecker {
  bool online = true;
  final StreamController<bool> controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isConnected() async => online;

  @override
  Stream<bool> get onConnectivityChanged => controller.stream;

  void emit(bool value) {
    online = value;
    controller.add(value);
  }
}

class _MockPainRemote extends Mock implements PainEntryRemoteSource {}

class _MockRoutineRemote extends Mock implements RoutineRemoteSource {}

class _MockRoutineItemRemote extends Mock implements RoutineItemRemoteSource {}

class _MockBreakRemote extends Mock implements BreakScheduleRemoteSource {}

class _MockSessionRemote extends Mock implements SessionLogRemoteSource {}

class _MockFavouriteRemote extends Mock implements FavouriteRemoteSource {}

class _MockProfileRemote extends Mock implements ProfileRemoteSource {}

void main() {
  late AppDatabase db;
  late _FakeConnectivity connectivity;
  late _MockPainRemote painRemote;
  late _MockRoutineRemote routineRemote;
  late _MockRoutineItemRemote itemRemote;
  late _MockBreakRemote breakRemote;
  late _MockSessionRemote sessionRemote;
  late _MockFavouriteRemote favRemote;
  late _MockProfileRemote profileRemote;
  late List<Duration> recordedDelays;
  late DateTime now;
  late SyncService service;

  setUpAll(() {
    final t0 = DateTime.utc(2026, 1, 1);
    registerFallbackValue(
      PainEntry(
        id: 'f',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 1,
        painType: 'stiff',
        note: null,
        loggedAt: t0,
      ),
    );
    registerFallbackValue(
      Routine(
        id: 'r',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        name: 'n',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: false,
        description: null,
      ),
    );
    registerFallbackValue(
      RoutineItem(
        id: 'ri',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        routineId: 'r',
        exerciseId: 'e',
        position: 0,
        durationSeconds: 30,
      ),
    );
  });

  setUp(() {
    db = AppDatabase.inMemory();
    connectivity = _FakeConnectivity();
    painRemote = _MockPainRemote();
    routineRemote = _MockRoutineRemote();
    itemRemote = _MockRoutineItemRemote();
    breakRemote = _MockBreakRemote();
    sessionRemote = _MockSessionRemote();
    favRemote = _MockFavouriteRemote();
    profileRemote = _MockProfileRemote();
    recordedDelays = [];
    now = DateTime.utc(2026, 3, 1, 12, 0);

    // Default empty pull responses.
    when(() => profileRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => routineRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => itemRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => breakRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => sessionRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => favRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));

    service = SyncService(
      db: db,
      connectivity: connectivity,
      getCurrentUid: () => 'u1',
      painRemoteFactory: (_) => painRemote,
      routineRemoteFactory: (_) => routineRemote,
      routineItemRemoteFactory: (_) => itemRemote,
      breakRemoteFactory: (_) => breakRemote,
      sessionRemoteFactory: (_) => sessionRemote,
      favouriteRemoteFactory: (_) => favRemote,
      profileRemoteFactory: (_) => profileRemote,
      clock: () => now,
      delay: (d) async => recordedDelays.add(d),
      debounceDuration: const Duration(milliseconds: 30),
      periodicInterval: const Duration(minutes: 15),
    );
  });

  tearDown(() async {
    await service.dispose();
    await connectivity.controller.close();
    await db.close();
  });

  PainEntriesCompanion makePain(String id, DateTime ts, {int level = 5}) {
    return PainEntriesCompanion.insert(
      id: id,
      userId: 'u1',
      createdAt: ts,
      updatedAt: ts,
      bodyArea: 'neck',
      side: 'both',
      painLevel: level,
      painType: 'stiff',
      loggedAt: ts,
    );
  }

  test('push success marks synced; row edited during push stays pending',
      () async {
    await db.painDao.insertEntry(makePain('p1', now));
    await db.painDao.insertEntry(makePain('p2', now));

    when(() => painRemote.upsert(any())).thenAnswer((invocation) async {
      final row = invocation.positionalArguments.first as PainEntry;
      if (row.id == 'p2') {
        // Simulate local edit during the in-flight HTTP request.
        await db.painDao.updateEntry(
          const PainEntriesCompanion(
            id: Value('p2'),
            painLevel: Value(8),
          ),
        );
      }
      return Success(row);
    });

    final result = await service.syncNow();
    expect(result, isA<Success<SyncSummary>>());
    expect(result.getOrNull()!.pushed, 2);

    final rows = await db.select(db.painEntries).get();
    final p1 = rows.firstWhere((r) => r.id == 'p1');
    final p2 = rows.firstWhere((r) => r.id == 'p2');
    expect(p1.syncStatus, local_sync.SyncStatus.synced.value);
    expect(p2.syncStatus, local_sync.SyncStatus.pending.value);
  });

  test('push failure retries with exponential backoff then marks failed',
      () async {
    await db.painDao.insertEntry(makePain('p1', now));

    when(() => painRemote.upsert(any())).thenAnswer(
      (_) async => const Failure(ServerFailure(statusCode: 500)),
    );

    final result = await service.syncNow();
    expect(result, isA<Success<SyncSummary>>());
    expect(result.getOrNull()!.failed, 1);

    expect(
      recordedDelays.map((d) => d.inSeconds).toList(),
      [2, 4, 8, 16],
    );

    final p1 = (await db.select(db.painEntries).get()).single;
    expect(p1.syncStatus, local_sync.SyncStatus.failed.value);
    expect(p1.syncAttempts, 5);
    expect(p1.lastError, isNotNull);
  });

  test('network error stops push early and sets offline without burning attempts',
      () async {
    await db.painDao.insertEntry(makePain('p1', now));
    await db.painDao.insertEntry(makePain('p2', now.add(const Duration(seconds: 1))));

    when(() => painRemote.upsert(any())).thenAnswer(
      (_) async => const Failure(NetworkFailure()),
    );

    final result = await service.syncNow();
    expect(result, isA<Failure<SyncSummary>>());
    expect((result as Failure).failure, isA<NetworkFailure>());
    expect(service.currentStatus, isA<SyncStatusOffline>());

    verify(() => painRemote.upsert(any())).called(1);
    final rows = await db.select(db.painEntries).get();
    expect(rows.every((r) => r.syncAttempts == 0), isTrue);
  });

  test('pull paginates across pages and updates lastSyncedAt only on full success',
      () async {
    final t1 = DateTime.utc(2026, 3, 1, 10, 0);
    final t2 = DateTime.utc(2026, 3, 1, 11, 0);
    final p1 = PainEntry(
      id: 'p1',
      userId: 'u1',
      createdAt: t1,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'neck',
      side: 'both',
      painLevel: 3,
      painType: 'stiff',
      note: null,
      loggedAt: t1,
    );
    final p2 = p1.copyWith(id: 'p2', updatedAt: t2, loggedAt: t2);

    when(() => painRemote.listChangedSince(null, pageSize: any(named: 'pageSize')))
        .thenAnswer(
      (_) async => Success((items: [p1], hasMore: true, nextSince: t1)),
    );
    when(() => painRemote.listChangedSince(t1, pageSize: any(named: 'pageSize')))
        .thenAnswer(
      (_) async => Success((items: [p2], hasMore: false, nextSince: t2)),
    );

    final res = await service.syncNow();
    expect(res.getOrNull()!.pulled, 2);

    final lastSynced = await db.syncMetaDao.getLastSynced('pain_entries');
    expect(lastSynced, t2.subtract(const Duration(seconds: 2)));

    // Failure mid-pull on second page must leave lastSyncedAt unchanged.
    final t3 = DateTime.utc(2026, 3, 1, 12, 0);
    when(() => painRemote.listChangedSince(lastSynced, pageSize: any(named: 'pageSize')))
        .thenAnswer(
      (_) async => Success((items: [p2.copyWith(id: 'p3', updatedAt: t3)], hasMore: true, nextSince: t3)),
    );
    when(() => painRemote.listChangedSince(t3, pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Failure(ServerFailure(statusCode: 503)));

    final failRes = await service.syncNow();
    expect(failRes, isA<Failure<SyncSummary>>());
    expect(
      await db.syncMetaDao.getLastSynced('pain_entries'),
      lastSynced,
    );
  });

  test('last-write-wins both directions and tombstone handling', () async {
    final t1 = DateTime.utc(2026, 3, 1, 10, 0);
    final t2 = DateTime.utc(2026, 3, 1, 11, 0);

    // Local pending row at t2 (newer than remote t1).
    await db.painDao.insertEntry(makePain('p_local_wins', t2, level: 7));
    // Local synced row at t1 (older than remote t2).
    await db.painDao.insertEntry(makePain('p_remote_wins', t1, level: 5));
    await db.painDao.markSynced('p_remote_wins');
    // Local row to be deleted via tombstone.
    await db.painDao.insertEntry(makePain('p_tombstone', t1, level: 2));
    await db.painDao.markSynced('p_tombstone');

    when(() => painRemote.upsert(any())).thenAnswer(
      (inv) async => Success(inv.positionalArguments.first as PainEntry),
    );

    final remoteOlder = PainEntry(
      id: 'p_local_wins',
      userId: 'u1',
      createdAt: t1,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'neck',
      side: 'both',
      painLevel: 1,
      painType: 'stiff',
      note: null,
      loggedAt: t1,
    );
    final remoteNewer = remoteOlder.copyWith(
      id: 'p_remote_wins',
      updatedAt: t2,
      painLevel: 2,
    );
    final remoteTombstone = remoteOlder.copyWith(
      id: 'p_tombstone',
      updatedAt: t2,
      isDeleted: true,
    );
    final remoteMissingTombstone = remoteOlder.copyWith(
      id: 'p_missing',
      updatedAt: t2,
      isDeleted: true,
    );

    when(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer(
      (_) async => Success((
        items: [
          remoteOlder,
          remoteNewer,
          remoteTombstone,
          remoteMissingTombstone,
        ],
        hasMore: false,
        nextSince: t2,
      )),
    );

    final res = await service.syncNow();
    final summary = res.getOrNull()!;
    expect(summary.conflictsResolved, 3);
    expect(summary.pulled, 2); // p_remote_wins + p_tombstone

    final visible = await db.painDao.watchAll('u1').first;
    expect(visible.map((e) => e.id).toSet(), {'p_local_wins', 'p_remote_wins'});
    expect(
      visible.firstWhere((e) => e.id == 'p_local_wins').painLevel,
      7,
    );
    expect(
      visible.firstWhere((e) => e.id == 'p_remote_wins').painLevel,
      2,
    );
  });

  test('presets are never pushed', () async {
    await db.routineDao.insertRoutine(
      RoutinesCompanion.insert(
        id: 'preset_1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        name: 'Preset',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: const Value(true),
      ),
    );

    await service.syncNow();
    verifyNever(() => routineRemote.upsert(any()));
  });

  test('connectivity none->connected, debounced writes, overlapping sync, and stop()',
      () async {
    connectivity.online = false;
    await service.start('u1');

    // Transition none -> connected triggers 1 sync.
    connectivity.emit(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    verify(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .called(greaterThanOrEqualTo(1));

    // Multiple rapid writes collapse into 1 debounced sync.
    when(() => painRemote.upsert(any())).thenAnswer(
      (inv) async => Success(inv.positionalArguments.first as PainEntry),
    );
    await db.painDao.insertEntry(makePain('d1', now));
    await db.painDao.insertEntry(makePain('d2', now));
    await Future<void>.delayed(const Duration(milliseconds: 80));

    final remaining = await service.countPending('u1');
    expect(remaining, 0);

    // Overlapping syncNow calls never run two cycles simultaneously.
    var activeCalls = 0;
    var maxConcurrent = 0;
    when(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async {
      activeCalls++;
      if (activeCalls > maxConcurrent) maxConcurrent = activeCalls;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      activeCalls--;
      return const Success((items: [], hasMore: false, nextSince: null));
    });

    await Future.wait([service.syncNow(), service.syncNow()]);
    expect(maxConcurrent, 1);

    // Sign-out cancels pending debounces.
    await db.painDao.insertEntry(makePain('d3', now));
    service.stop();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(await service.countPending('u1'), 1);
  });
}
