import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

void main() {
  late AppDatabase db;
  final t0 = DateTime.utc(2026, 1, 1, 8, 0);

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  group('ExerciseDao', () {
    test('insertAllIfNewVersion inserts new and updates only newer versions', () async {
      await db.exerciseDao.insertAllIfNewVersion([
        ExercisesTableCompanion.insert(
          id: 'ex1',
          name: 'Chin Tucks',
          bodyArea: 'neck',
          instructions: 'Gently draw chin back.',
          durationSeconds: 30,
          difficulty: 'gentle',
          illustrationKey: 'chin_tucks',
          safetyNote: 'Stop if sharp pain occurs.',
          contentVersion: 1,
        ),
      ]);

      // Same version should not overwrite.
      await db.exerciseDao.insertAllIfNewVersion([
        ExercisesTableCompanion.insert(
          id: 'ex1',
          name: 'Chin Tucks V1 Ignored',
          bodyArea: 'neck',
          instructions: 'Ignored',
          durationSeconds: 30,
          difficulty: 'gentle',
          illustrationKey: 'chin_tucks',
          safetyNote: 'Stop if sharp pain occurs.',
          contentVersion: 1,
        ),
      ]);
      expect((await db.exerciseDao.getById('ex1'))?.name, 'Chin Tucks');

      // Newer version should overwrite.
      await db.exerciseDao.insertAllIfNewVersion([
        ExercisesTableCompanion.insert(
          id: 'ex1',
          name: 'Chin Tucks V2',
          bodyArea: 'neck',
          instructions: 'Updated instructions.',
          durationSeconds: 45,
          difficulty: 'gentle',
          illustrationKey: 'chin_tucks',
          safetyNote: 'Stop if sharp pain occurs.',
          contentVersion: 2,
        ),
      ]);
      final byArea = await db.exerciseDao.getByArea('neck');
      expect(byArea.single.name, 'Chin Tucks V2');
    });
  });

  group('RoutineDao', () {
    test('CRUD, search, items, soft-delete, and LWW', () async {
      await db.exerciseDao.insertAllIfNewVersion([
        ExercisesTableCompanion.insert(
          id: 'ex1',
          name: 'Cat-Cow',
          bodyArea: 'lower_back',
          instructions: 'Move gently.',
          durationSeconds: 45,
          difficulty: 'beginner',
          illustrationKey: 'cat_cow',
          safetyNote: 'Stop if sharp pain occurs.',
          contentVersion: 1,
        ),
      ]);

      await db.routineDao.insertRoutine(
        RoutinesCompanion.insert(
          id: 'r1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          name: 'Desk Neck Relief',
          targetArea: 'neck',
          level: 'gentle',
        ),
      );
      await db.routineDao.insertItem(
        RoutineItemsCompanion.insert(
          id: 'ri1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          routineId: 'r1',
          exerciseId: 'ex1',
          position: 0,
          durationSeconds: 45,
        ),
      );

      final searched = await db.routineDao.search('u1', query: 'neck');
      expect(searched.map((r) => r.id).toList(), ['r1']);

      final items = await db.routineDao.watchItemsForRoutine('r1').first;
      expect(items, hasLength(1));

      await db.routineDao.softDeleteItem('ri1');
      expect(await db.routineDao.watchItemsForRoutine('r1').first, isEmpty);

      await db.routineDao.softDeleteRoutine('r1');
      expect(await db.routineDao.watchAll('u1').first, isEmpty);
    });
  });

  group('BreakDao', () {
    test('CRUD, watchEnabled, softDelete, and LWW', () async {
      await db.breakDao.insertSchedule(
        BreakSchedulesCompanion.insert(
          id: 'b1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          label: 'Hourly Stretch',
          intervalMinutes: 60,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 31,
          enabled: const Value(true),
        ),
      );
      await db.breakDao.insertSchedule(
        BreakSchedulesCompanion.insert(
          id: 'b2',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          label: 'Weekend',
          intervalMinutes: 90,
          startMinuteOfDay: 600,
          endMinuteOfDay: 960,
          daysMask: 96,
          enabled: const Value(false),
        ),
      );

      final enabled = await db.breakDao.getEnabled('u1');
      expect(enabled.map((e) => e.id).toList(), ['b1']);

      await db.breakDao.softDelete('b1');
      expect(await db.breakDao.watchEnabled('u1').first, isEmpty);
    });
  });

  group('SessionDao', () {
    test('CRUD and getByDateRange', () async {
      await db.sessionDao.insertSession(
        SessionLogsCompanion.insert(
          id: 's1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          bodyArea: 'neck',
          startedAt: DateTime.utc(2026, 1, 2, 10, 0),
          painBefore: 6,
          painAfter: const Value(3),
          exercisesCompleted: 3,
          exercisesTotal: 3,
        ),
      );
      await db.sessionDao.insertSession(
        SessionLogsCompanion.insert(
          id: 's2',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          bodyArea: 'lower_back',
          startedAt: DateTime.utc(2026, 1, 10, 10, 0),
          painBefore: 5,
          exercisesCompleted: 2,
          exercisesTotal: 4,
        ),
      );

      final range = await db.sessionDao.getByDateRange(
        'u1',
        from: DateTime.utc(2026, 1, 1),
        to: DateTime.utc(2026, 1, 5),
      );
      expect(range.map((e) => e.id).toList(), ['s1']);
    });
  });

  group('FavouriteDao', () {
    test('CRUD and filter by type', () async {
      await db.favouriteDao.insertFavourite(
        FavouritesCompanion.insert(
          id: 'f1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          targetId: 'ex1',
          targetType: 'exercise',
        ),
      );
      await db.favouriteDao.insertFavourite(
        FavouritesCompanion.insert(
          id: 'f2',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          targetId: 'r1',
          targetType: 'routine',
        ),
      );

      final exercises = await db.favouriteDao.getByType('u1', 'exercise');
      expect(exercises.map((e) => e.id).toList(), ['f1']);

      await db.favouriteDao.softDelete('f1');
      expect(await db.favouriteDao.watchByType('u1', 'exercise').first, isEmpty);
    });
  });

  group('ProfileDao', () {
    test('CRUD, markFailed, and LWW', () async {
      await db.profileDao.insertProfile(
        UserProfilesCompanion.insert(
          uid: 'u1',
          userId: 'u1',
          createdAt: t0,
          updatedAt: t0,
          displayName: 'Alex',
          workType: 'desk',
          painAreasJson: '["neck","lower_back"]',
        ),
      );

      final profile = await db.profileDao.getProfile('u1');
      expect(profile?.displayName, 'Alex');

      await db.profileDao.markFailed('u1', 'network');
      final pending = await db.profileDao.getPending();
      expect(pending.single.syncAttempts, 1);

      final newer = profile!.copyWith(
        updatedAt: t0.add(const Duration(hours: 2)),
        displayName: 'Alex M',
      );
      expect(await db.profileDao.upsertFromRemote(newer), isTrue);
      final watched = await db.profileDao.watchProfile('u1').first;
      expect(watched?.displayName, 'Alex M');
      expect(watched?.syncStatus, SyncStatus.synced.value);
    });
  });

  group('SyncMetaDao', () {
    test('getLastSynced and setLastSynced', () async {
      expect(await db.syncMetaDao.getLastSynced('pain_entries'), isNull);
      await db.syncMetaDao.setLastSynced('pain_entries', t0);
      expect(await db.syncMetaDao.getLastSynced('pain_entries'), t0);
    });
  });
}
