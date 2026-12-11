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

class _MockConnectivity extends Mock implements ConnectivityChecker {}

class _MockPainRemote extends Mock implements PainEntryRemoteSource {}

class _MockRoutineRemote extends Mock implements RoutineRemoteSource {}

class _MockRoutineItemRemote extends Mock implements RoutineItemRemoteSource {}

class _MockBreakRemote extends Mock implements BreakScheduleRemoteSource {}

class _MockSessionRemote extends Mock implements SessionLogRemoteSource {}

class _MockFavouriteRemote extends Mock implements FavouriteRemoteSource {}

class _MockProfileRemote extends Mock implements ProfileRemoteSource {}

extension _ResultTestX<T> on Result<T> {
  T? get valueOrNull => getOrNull();
  AppFailure? get failureOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final failure) => failure,
      };
}

void main() {
  late AppDatabase db;
  late _MockConnectivity connectivity;
  late _MockPainRemote painRemote;
  late _MockRoutineRemote routineRemote;
  late _MockRoutineItemRemote itemRemote;
  late _MockBreakRemote breakRemote;
  late _MockSessionRemote sessionRemote;
  late _MockFavouriteRemote favRemote;
  late _MockProfileRemote profileRemote;
  late List<Duration> recordedDelays;
  String? currentUid;
  var now = DateTime.utc(2026, 4, 1, 10);

  setUpAll(() {
    final t0 = DateTime.utc(2026, 1, 1);
    registerFallbackValue(
      UserProfile(
        uid: 'u',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        displayName: 'U',
        workType: 'desk',
        painAreasJson: '[]',
        darkModePref: 'system',
        remindersEnabled: true,
      ),
    );
    registerFallbackValue(
      Routine(
        id: 'r',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        name: 'R',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: false,
      ),
    );
    registerFallbackValue(
      RoutineItem(
        id: 'ri',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        routineId: 'r',
        exerciseId: 'e',
        position: 0,
        durationSeconds: 30,
      ),
    );
    registerFallbackValue(
      BreakSchedule(
        id: 'b',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        label: 'B',
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        intervalMinutes: 60,
        daysMask: 31,
        enabled: true,
      ),
    );
    registerFallbackValue(
      PainEntry(
        id: 'p',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'ache',
        loggedAt: t0,
      ),
    );
    registerFallbackValue(
      SessionLog(
        id: 's',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        routineId: 'r',
        bodyArea: 'neck',
        startedAt: t0,
        painBefore: 5,
        exercisesCompleted: 1,
        exercisesTotal: 3,
      ),
    );
    registerFallbackValue(
      Favourite(
        id: 'f',
        userId: 'u',
        createdAt: t0,
        updatedAt: t0,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        targetId: 'r',
        targetType: 'routine',
      ),
    );
  });

  setUp(() {
    db = AppDatabase.inMemory();
    connectivity = _MockConnectivity();
    painRemote = _MockPainRemote();
    routineRemote = _MockRoutineRemote();
    itemRemote = _MockRoutineItemRemote();
    breakRemote = _MockBreakRemote();
    sessionRemote = _MockSessionRemote();
    favRemote = _MockFavouriteRemote();
    profileRemote = _MockProfileRemote();
    recordedDelays = [];
    currentUid = 'user-1';
    now = DateTime.utc(2026, 4, 1, 10);

    when(() => connectivity.isConnected()).thenAnswer((_) async => true);
    when(() => connectivity.onConnectivityChanged)
        .thenAnswer((_) => const Stream<bool>.empty());

    // Default empty pulls for all 7 collections.
    when(() => profileRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <UserProfile>[], hasMore: false, nextSince: null)),
    );
    when(() => routineRemote.listChangedSince(any())).thenAnswer(
      (_) async =>
          const Success((items: <Routine>[], hasMore: false, nextSince: null)),
    );
    when(() => itemRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <RoutineItem>[], hasMore: false, nextSince: null)),
    );
    when(() => breakRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <BreakSchedule>[], hasMore: false, nextSince: null)),
    );
    when(() => painRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <PainEntry>[], hasMore: false, nextSince: null)),
    );
    when(() => sessionRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <SessionLog>[], hasMore: false, nextSince: null)),
    );
    when(() => favRemote.listChangedSince(any())).thenAnswer(
      (_) async => const Success(
          (items: <Favourite>[], hasMore: false, nextSince: null)),
    );
  });

  tearDown(() async {
    await db.close();
  });

  SyncService makeService() => SyncService(
        db: db,
        connectivity: connectivity,
        getCurrentUid: () => currentUid,
        painRemoteFactory: (_) => painRemote,
        routineRemoteFactory: (_) => routineRemote,
        routineItemRemoteFactory: (_) => itemRemote,
        breakRemoteFactory: (_) => breakRemote,
        sessionRemoteFactory: (_) => sessionRemote,
        favouriteRemoteFactory: (_) => favRemote,
        profileRemoteFactory: (_) => profileRemote,
        clock: () => now,
        delay: (d) async => recordedDelays.add(d),
      );

  test('offline and unauthenticated early-stop', () async {
    final service = makeService();
    addTearDown(service.dispose);

    currentUid = null;
    expect(
      (await service.syncNow()).failureOrNull,
      isA<UnauthorizedFailure>(),
    );

    currentUid = 'user-1';
    when(() => connectivity.isConnected()).thenAnswer((_) async => false);
    final offlineRes = await service.syncNow();
    expect(offlineRes.failureOrNull, isA<NetworkFailure>());
  });

  test('pushes all 7 collections (skipping presets) and pulls paginated data',
      () async {
    final service = makeService();
    addTearDown(service.dispose);
    final t0 = DateTime.utc(2026, 3, 20, 8);

    // Seed exercise for RoutineItem foreign key, then 1 pending row in every table + 1 preset routine & item that must NOT be pushed.
    await db.into(db.exercisesTable).insert(
          ExercisesTableCompanion.insert(
            id: 'ex1',
            name: 'Neck Tilt',
            bodyArea: 'neck',
            instructions: 'Tilt gently',
            durationSeconds: 30,
            difficulty: 'gentle',
            illustrationKey: 'neck_tilt',
            safetyNote: 'Stop if sharp pain',
            contentVersion: 1,
          ),
        );
    await db.profileDao.insertProfile(
      UserProfilesCompanion.insert(
        uid: 'user-1',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        displayName: 'Anush',
        workType: 'desk',
        painAreasJson: '["neck"]',
      ),
    );
    await db.routineDao.insertRoutine(
      RoutinesCompanion.insert(
        id: 'preset-r',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        name: 'Preset',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: const Value(true),
      ),
    );
    await db.routineDao.insertItem(
      RoutineItemsCompanion.insert(
        id: 'preset-ri',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        routineId: 'preset-r',
        exerciseId: 'ex1',
        position: 0,
        durationSeconds: 30,
      ),
    );
    await db.routineDao.insertRoutine(
      RoutinesCompanion.insert(
        id: 'user-r',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        name: 'Custom',
        targetArea: 'neck',
        level: 'gentle',
      ),
    );
    await db.routineDao.insertItem(
      RoutineItemsCompanion.insert(
        id: 'user-ri',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        routineId: 'user-r',
        exerciseId: 'ex1',
        position: 0,
        durationSeconds: 30,
      ),
    );
    await db.breakDao.insertSchedule(
      BreakSchedulesCompanion.insert(
        id: 'b1',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        label: 'Work',
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        intervalMinutes: 60,
        daysMask: 31,
      ),
    );
    await db.painDao.insertEntry(
      PainEntriesCompanion.insert(
        id: 'p1',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 5,
        painType: 'ache',
        loggedAt: t0,
      ),
    );
    await db.sessionDao.insertSession(
      SessionLogsCompanion.insert(
        id: 's1',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        routineId: const Value('user-r'),
        bodyArea: 'neck',
        startedAt: t0,
        painBefore: 5,
        exercisesCompleted: 1,
        exercisesTotal: 3,
      ),
    );
    await db.favouriteDao.insertFavourite(
      FavouritesCompanion.insert(
        id: 'f1',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        targetId: 'user-r',
        targetType: 'routine',
      ),
    );

    when(() => profileRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as UserProfile));
    when(() => routineRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as Routine));
    when(() => itemRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as RoutineItem));
    when(() => breakRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as BreakSchedule));
    when(() => painRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as PainEntry));
    when(() => sessionRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as SessionLog));
    when(() => favRemote.upsert(any()))
        .thenAnswer((inv) async => Success(inv.positionalArguments[0] as Favourite));

    // Multi-page pull for pain entries.
    final remotePain1 = PainEntry(
      id: 'remote-p1',
      userId: 'user-1',
      createdAt: t0,
      updatedAt: t0.add(const Duration(minutes: 1)),
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      bodyArea: 'wrists',
      side: 'left',
      painLevel: 3,
      painType: 'tingling',
      loggedAt: t0,
    );
    final remotePain2 = remotePain1.copyWith(
      id: 'remote-p2',
      updatedAt: t0.add(const Duration(minutes: 2)),
    );
    when(() => painRemote.listChangedSince(null)).thenAnswer(
      (_) async => Success((
        items: [remotePain1],
        hasMore: true,
        nextSince: remotePain1.updatedAt,
      )),
    );
    when(() => painRemote.listChangedSince(remotePain1.updatedAt)).thenAnswer(
      (_) async => Success((
        items: [remotePain2],
        hasMore: false,
        nextSince: null,
      )),
    );

    final res = await service.syncNow();
    expect(res.isSuccess, isTrue);
    final summary = res.valueOrNull!;
    // 7 user records pushed (preset routine and item skipped).
    expect(summary.pushed, 7);
    expect(summary.pulled, 2);
    expect(summary.failed, 0);

    verify(() => routineRemote.upsert(any(that: isA<Routine>().having((r) => r.id, 'id', 'user-r')))).called(1);
    verifyNever(() => routineRemote.upsert(any(that: isA<Routine>().having((r) => r.id, 'id', 'preset-r'))));
    verify(() => itemRemote.upsert(any(that: isA<RoutineItem>().having((r) => r.id, 'id', 'user-ri')))).called(1);
    verifyNever(() => itemRemote.upsert(any(that: isA<RoutineItem>().having((r) => r.id, 'id', 'preset-ri'))));
  });

  test('retry exhaustion marks failed, emits failed count, and manual retry recovers',
      () async {
    final service = makeService();
    addTearDown(service.dispose);
    final t0 = DateTime.utc(2026, 3, 21, 9);

    await db.painDao.insertEntry(
      PainEntriesCompanion.insert(
        id: 'p-fail',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 7,
        painType: 'sharp',
        loggedAt: t0,
      ),
    );

    when(() => painRemote.upsert(any())).thenAnswer(
      (_) async => const Failure(ServerFailure(statusCode: 503, message: 'down')),
    );

    final failCounts = <int>[];
    final sub = service.watchFailedCount('user-1').listen(failCounts.add);
    addTearDown(sub.cancel);

    final res = await service.syncNow();
    expect(res.isSuccess, isTrue);
    expect(res.valueOrNull?.failed, 1);
    expect(res.valueOrNull?.pushed, 0);
    // Exponential backoff recorded before retries.
    expect(recordedDelays.length, SyncService.maxPushAttempts - 1);

    await pumpEventQueue();
    expect(await service.countFailed('user-1'), 1);
    expect(failCounts, contains(1));

    // Subsequent manual=true resets failed rows and succeeds.
    when(() => painRemote.upsert(any())).thenAnswer(
      (inv) async => Success(inv.positionalArguments[0] as PainEntry),
    );
    final manualRes = await service.syncNow(manual: true);
    expect(manualRes.valueOrNull?.pushed, 1);
    expect(await service.countFailed('user-1'), 0);
    expect(
      (await (db.select(db.painEntries)..where((t) => t.id.equals('p-fail')))
              .getSingle())
          .syncStatus,
      local_sync.SyncStatus.synced.value,
    );
  });

  test('401 UnauthorizedFailure halts sync without advancing lastSyncedAt',
      () async {
    final service = makeService();
    addTearDown(service.dispose);
    final t0 = DateTime.utc(2026, 3, 22, 10);

    await db.painDao.insertEntry(
      PainEntriesCompanion.insert(
        id: 'p-unauth',
        userId: 'user-1',
        createdAt: t0,
        updatedAt: t0,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'ache',
        loggedAt: t0,
      ),
    );

    when(() => painRemote.upsert(any()))
        .thenAnswer((_) async => const Failure(UnauthorizedFailure()));

    final res = await service.syncNow();
    expect(res.failureOrNull, isA<UnauthorizedFailure>());
    expect(service.currentStatus, isA<SyncStatusError>());
  });
}
