import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/break_dao.dart';
import 'package:suvamove/data/local/daos/favourite_dao.dart';
import 'package:suvamove/data/local/daos/pain_dao.dart';
import 'package:suvamove/data/local/daos/profile_dao.dart';
import 'package:suvamove/data/local/daos/routine_dao.dart';
import 'package:suvamove/data/local/daos/session_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

void main() {
  late AppDatabase db;
  late RoutineDao routineDao;
  late FavouriteDao favouriteDao;
  late SessionDao sessionDao;
  late BreakDao breakDao;
  late ProfileDao profileDao;
  late PainDao painDao;

  setUp(() {
    db = AppDatabase.inMemory();
    routineDao = RoutineDao(db);
    favouriteDao = FavouriteDao(db);
    sessionDao = SessionDao(db);
    breakDao = BreakDao(db);
    profileDao = ProfileDao(db);
    painDao = PainDao(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('RoutineDao search, update, softDelete, restore, and LWW sync methods',
      () async {
    final t0 = DateTime.utc(2026, 3, 1, 10);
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
    await routineDao.insertRoutine(
      RoutinesCompanion.insert(
        id: 'r1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        name: 'Neck Mobility',
        targetArea: 'neck',
        level: 'gentle',
      ),
    );
    await routineDao.insertRoutine(
      RoutinesCompanion.insert(
        id: 'r2',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        name: 'Back Unwind',
        targetArea: 'lower_back',
        level: 'gentle',
      ),
    );

    // search with query and targetArea filters.
    expect((await routineDao.search('u1', query: 'neck')).map((r) => r.id),
        ['r1']);
    expect(
        (await routineDao.search('u1', targetArea: 'lower_back'))
            .map((r) => r.id),
        ['r2']);

    // updateRoutine, softDeleteRoutine, restoreRoutine, markFailed, markSynced.
    await routineDao.updateRoutine(
      const RoutinesCompanion(id: Value('r1'), name: Value('Neck Flow')),
    );
    await routineDao.softDeleteRoutine('r1');
    expect((await routineDao.watchAll('u1').first).map((r) => r.id), ['r2']);
    await routineDao.restoreRoutine('r1');
    expect(
      (await routineDao.watchAll('u1').first).map((r) => r.id),
      containsAll(['r1', 'r2']),
    );

    await routineDao.markRoutineFailed('r1', 'timeout');
    var pendingRoutines = await routineDao.getPendingRoutines();
    expect(
      pendingRoutines.firstWhere((r) => r.id == 'r1').syncStatus,
      SyncStatus.failed.value,
    );
    expect(pendingRoutines.firstWhere((r) => r.id == 'r1').syncAttempts, 1);

    await routineDao.markRoutineSynced('r1');
    pendingRoutines = await routineDao.getPendingRoutines();
    expect(pendingRoutines.any((r) => r.id == 'r1'), isFalse);

    // LWW upsertRoutineFromRemote: older/equal rejected, newer accepted.
    final currentR1 = await (db.select(db.routines)
          ..where((t) => t.id.equals('r1')))
        .getSingle();
    final olderRemote = currentR1.copyWith(
      name: 'Old Name',
      updatedAt: currentR1.updatedAt.subtract(const Duration(seconds: 5)),
    );
    expect(await routineDao.upsertRoutineFromRemote(olderRemote), isFalse);

    final newerRemote = currentR1.copyWith(
      name: 'Remote Newer Name',
      updatedAt: currentR1.updatedAt.add(const Duration(seconds: 10)),
    );
    expect(await routineDao.upsertRoutineFromRemote(newerRemote), isTrue);
    final updatedR1 = await (db.select(db.routines)
          ..where((t) => t.id.equals('r1')))
        .getSingle();
    expect(updatedR1.name, 'Remote Newer Name');

    // Routine items CRUD + sync + LWW.
    await routineDao.insertItem(
      RoutineItemsCompanion.insert(
        id: 'ri1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        routineId: 'r1',
        exerciseId: 'ex1',
        position: 0,
        durationSeconds: 30,
      ),
    );
    await routineDao.updateItem(
      const RoutineItemsCompanion(id: Value('ri1'), durationSeconds: Value(45)),
    );
    await routineDao.softDeleteItem('ri1');
    expect(await routineDao.watchItemsForRoutine('r1').first, isEmpty);
    await routineDao.restoreItem('ri1');
    expect((await routineDao.watchItemsForRoutine('r1').first).length, 1);

    await routineDao.markItemFailed('ri1', 'net');
    expect((await routineDao.getPendingItems()).single.syncAttempts, 1);
    await routineDao.markItemSynced('ri1');
    expect(await routineDao.getPendingItems(), isEmpty);

    final currentItem = await (db.select(db.routineItems)
          ..where((t) => t.id.equals('ri1')))
        .getSingle();
    expect(
      await routineDao.upsertItemFromRemote(
        currentItem.copyWith(
          durationSeconds: 20,
          updatedAt: currentItem.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await routineDao.upsertItemFromRemote(
        currentItem.copyWith(
          durationSeconds: 60,
          updatedAt: currentItem.updatedAt.add(const Duration(seconds: 5)),
        ),
      ),
      isTrue,
    );
  });

  test('FavouriteDao and SessionDao sync lifecycle and LWW', () async {
    final t0 = DateTime.utc(2026, 3, 2, 10);

    // FavouriteDao
    await favouriteDao.insertFavourite(
      FavouritesCompanion.insert(
        id: 'fav1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        targetId: 'r1',
        targetType: 'routine',
      ),
    );
    await favouriteDao.updateFavourite(
      const FavouritesCompanion(id: Value('fav1'), targetId: Value('r2')),
    );
    await favouriteDao.softDelete('fav1');
    await favouriteDao.markFailed('fav1', 'err');
    expect((await favouriteDao.getPending()).single.syncAttempts, 1);
    await favouriteDao.markSynced('fav1');
    expect(await favouriteDao.getPending(), isEmpty);

    final favRow = await (db.select(db.favourites)
          ..where((t) => t.id.equals('fav1')))
        .getSingle();
    expect(
      await favouriteDao.upsertFromRemote(
        favRow.copyWith(
          updatedAt: favRow.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await favouriteDao.upsertFromRemote(
        favRow.copyWith(
          isDeleted: false,
          updatedAt: favRow.updatedAt.add(const Duration(seconds: 10)),
        ),
      ),
      isTrue,
    );

    // SessionDao
    await sessionDao.insertSession(
      SessionLogsCompanion.insert(
        id: 's1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        routineId: const Value(null),
        bodyArea: 'neck',
        startedAt: t0,
        painBefore: 5,
        exercisesCompleted: 1,
        exercisesTotal: 3,
      ),
    );
    await sessionDao.softDelete('s1');
    expect(await sessionDao.watchAll('u1').first, isEmpty);
    await sessionDao.markFailed('s1', 'err');
    expect((await sessionDao.getPending()).single.syncAttempts, 1);
    await sessionDao.markSynced('s1');
    expect(await sessionDao.getPending(), isEmpty);

    final sessionRow = await (db.select(db.sessionLogs)
          ..where((t) => t.id.equals('s1')))
        .getSingle();
    expect(
      await sessionDao.upsertFromRemote(
        sessionRow.copyWith(
          updatedAt: sessionRow.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await sessionDao.upsertFromRemote(
        sessionRow.copyWith(
          isDeleted: false,
          exercisesCompleted: 3,
          updatedAt: sessionRow.updatedAt.add(const Duration(seconds: 10)),
        ),
      ),
      isTrue,
    );
  });

  test('BreakDao, ProfileDao, and PainDao sync lifecycle and LWW', () async {
    final t0 = DateTime.utc(2026, 3, 3, 8);

    // BreakDao
    await breakDao.insertSchedule(
      BreakSchedulesCompanion.insert(
        id: 'b1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        label: 'Morning',
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        intervalMinutes: 60,
        daysMask: 31,
      ),
    );
    await breakDao.setEnabled('b1', false);
    await breakDao.softDelete('b1');
    await breakDao.restore('b1');
    await breakDao.markFailed('b1', 'err');
    expect((await breakDao.getPending()).single.syncAttempts, 1);
    await breakDao.markSynced('b1');
    expect(await breakDao.getPending(), isEmpty);

    final breakRow = await (db.select(db.breakSchedules)
          ..where((t) => t.id.equals('b1')))
        .getSingle();
    expect(
      await breakDao.upsertFromRemote(
        breakRow.copyWith(
          updatedAt: breakRow.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await breakDao.upsertFromRemote(
        breakRow.copyWith(
          label: 'Remote Break',
          updatedAt: breakRow.updatedAt.add(const Duration(seconds: 5)),
        ),
      ),
      isTrue,
    );

    // ProfileDao
    await profileDao.insertProfile(
      UserProfilesCompanion.insert(
        uid: 'u1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        displayName: 'Anush',
        workType: 'desk',
        painAreasJson: '["neck"]',
      ),
    );
    await profileDao.softDelete('u1');
    expect(await profileDao.getProfile('u1'), isNull);
    await profileDao.markFailed('u1', 'err');
    expect((await profileDao.getPending()).single.syncAttempts, 1);
    await profileDao.markSynced('u1');
    expect(await profileDao.getPending(), isEmpty);

    final profileRow = await (db.select(db.userProfiles)
          ..where((t) => t.uid.equals('u1')))
        .getSingle();
    expect(
      await profileDao.upsertFromRemote(
        profileRow.copyWith(
          updatedAt: profileRow.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await profileDao.upsertFromRemote(
        profileRow.copyWith(
          isDeleted: false,
          displayName: 'Remote Anush',
          updatedAt: profileRow.updatedAt.add(const Duration(seconds: 5)),
        ),
      ),
      isTrue,
    );

    // PainDao
    await painDao.insertEntry(
      PainEntriesCompanion.insert(
        id: 'p1',
        userId: 'u1',
        createdAt: t0,
        updatedAt: t0,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 5,
        painType: 'ache',
        loggedAt: t0,
      ),
    );
    await painDao.markFailed('p1', 'err');
    expect((await painDao.getPending()).single.syncAttempts, 1);
    await painDao.markSynced('p1');
    expect(await painDao.getPending(), isEmpty);

    final painRow = await (db.select(db.painEntries)
          ..where((t) => t.id.equals('p1')))
        .getSingle();
    expect(
      await painDao.upsertFromRemote(
        painRow.copyWith(
          updatedAt: painRow.updatedAt.subtract(const Duration(seconds: 1)),
        ),
      ),
      isFalse,
    );
    expect(
      await painDao.upsertFromRemote(
        painRow.copyWith(
          painLevel: 2,
          updatedAt: painRow.updatedAt.add(const Duration(seconds: 5)),
        ),
      ),
      isTrue,
    );
  });
}
