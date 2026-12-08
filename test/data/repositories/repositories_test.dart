import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/favourite_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/uuid.dart';

class _CountingSyncRequester implements SyncRequester {
  int count = 0;

  @override
  void requestSync() {
    count++;
  }
}

class _MockAuthDataSource extends Mock implements AuthDataSource {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late _CountingSyncRequester syncRequester;
  late DateTime now;
  const uid = 'u1';

  setUp(() async {
    db = AppDatabase.inMemory();
    syncRequester = _CountingSyncRequester();
    now = DateTime.utc(2026, 4, 15, 10, 0);
    await SeedService(db).seed();
  });

  tearDown(() async {
    await db.close();
  });

  group('PainRepository', () {
    test('create/update/softDelete sets pending, requests sync, and validates',
        () async {
      final repo = PainRepository(
        painDao: db.painDao,
        getCurrentUserId: () => uid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      final invalid = await repo.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: 11,
        painType: 'stiff',
        loggedAt: now.add(const Duration(minutes: 5)),
      );
      expect((invalid as Failure).failure, isA<ValidationFailure>());
      expect(syncRequester.count, 0);

      final created = await repo.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: 5,
        painType: 'stiff',
      );
      final id = created.getOrNull()!;
      expect(syncRequester.count, 1);

      var rows = await repo.watchAll().first;
      expect(rows.single.syncStatus, SyncStatus.pending.value);

      await repo.update(
        id: id,
        bodyArea: 'neck',
        side: 'left',
        painLevel: 3,
        painType: 'ache',
      );
      expect(syncRequester.count, 2);

      await repo.softDelete(id);
      expect(syncRequester.count, 3);
      rows = await repo.watchAll().first;
      expect(rows, isEmpty);
    });
  });

  group('ExerciseRepository', () {
    test('reads and searches seeded exercises', () async {
      final repo = ExerciseRepository(exerciseDao: db.exerciseDao);
      expect(await repo.watchAll().first, hasLength(28));
      expect(await repo.watchByArea('neck').first, hasLength(5));
      final search = await repo.search('chin');
      expect(search.getOrNull()!.any((e) => e.id == 'neck_chin_tuck'), isTrue);
    });
  });

  group('RoutineRepository', () {
    test('atomic transaction rollback on invalid exerciseId, uniqueness, preset guards, duplicate, reorder',
        () async {
      final repo = RoutineRepository(
        db: db,
        getCurrentUserId: () => uid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      // Force FK failure mid-transaction (invalid exerciseId) -> nothing saved!
      final rollbackRes = await repo.create(
        name: 'Atomic Test',
        targetArea: 'neck',
        level: 'gentle',
        items: const [
          RoutineItemInput(exerciseId: 'non_existent_ex', durationSeconds: 30),
        ],
      );
      expect(rollbackRes, isA<Failure<String>>());
      final userRoutinesAfterFail = await (db.select(db.routines)
            ..where((t) => t.userId.equals(uid)))
          .get();
      expect(userRoutinesAfterFail, isEmpty);

      // Valid create
      final created = await repo.create(
        name: 'My Neck Flow',
        targetArea: 'neck',
        level: 'gentle',
        items: const [
          RoutineItemInput(exerciseId: 'neck_chin_tuck', durationSeconds: 30),
          RoutineItemInput(exerciseId: 'neck_side_tilt', durationSeconds: 40),
        ],
      );
      final rId = created.getOrNull()!;
      expect(syncRequester.count, 1);

      // Duplicate name rejected (case-insensitive)
      final dupName = await repo.create(
        name: 'my neck flow',
        targetArea: 'neck',
        level: 'gentle',
        items: const [
          RoutineItemInput(exerciseId: 'neck_chin_tuck', durationSeconds: 30),
        ],
      );
      expect((dupName as Failure).failure, isA<ValidationFailure>());

      // Reorder persists positions
      final detail = await repo.watchById(rId).first;
      final itemIds = detail!.items.map((e) => e.item.id).toList();
      await repo.reorderItems(
        routineId: rId,
        orderedItemIds: [itemIds[1], itemIds[0]],
      );
      final reordered = await repo.watchById(rId).first;
      expect(
        reordered!.items.map((e) => e.item.exerciseId).toList(),
        ['neck_side_tilt', 'neck_chin_tuck'],
      );

      // Presets cannot be edited or deleted
      expect(
        (await repo.update(
          id: 'preset_neck_release',
          name: 'Hacked',
          targetArea: 'neck',
          level: 'gentle',
          items: const [
            RoutineItemInput(exerciseId: 'neck_chin_tuck', durationSeconds: 30),
          ],
        ) as Failure)
            .failure,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.softDelete('preset_neck_release') as Failure).failure,
        isA<ValidationFailure>(),
      );

      // Duplicate preset creates user routine
      final copiedId = (await repo.duplicatePreset('preset_neck_release')).getOrNull()!;
      final copiedDetail = await repo.watchById(copiedId).first;
      expect(copiedDetail!.routine.isPreset, isFalse);
      expect(copiedDetail.items, isNotEmpty);
    });
  });

  group('BreakRepository, SessionRepository, FavouriteRepository, ProfileRepository',
      () {
    test('BreakRepository validates and performs CRUD', () async {
      final repo = BreakRepository(
        breakDao: db.breakDao,
        getCurrentUserId: () => uid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      final invalid = await repo.create(
        label: '',
        intervalMinutes: 10,
        startMinuteOfDay: 600,
        endMinuteOfDay: 500,
        daysMask: 0,
      );
      expect((invalid as Failure).failure, isA<ValidationFailure>());

      final id = (await repo.create(
        label: 'Hourly',
        intervalMinutes: 60,
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        daysMask: 31,
      ))
          .getOrNull()!;
      expect(await repo.watchEnabled().first, hasLength(1));
      await repo.softDelete(id);
      expect(await repo.watchEnabled().first, isEmpty);
    });

    test('SessionRepository start, complete, and cancel', () async {
      final repo = SessionRepository(
        sessionDao: db.sessionDao,
        getCurrentUserId: () => uid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      final s1 = (await repo.startSession(
        bodyArea: 'neck',
        painBefore: 6,
        exercisesTotal: 4,
      ))
          .getOrNull()!;
      final completed = (await repo.completeSession(
        sessionId: s1.id,
        painAfter: 3,
        exercisesCompleted: 4,
      ))
          .getOrNull()!;
      expect(completed.painAfter, 3);
      expect(completed.completedAt, isNotNull);

      final s2 = (await repo.startSession(
        bodyArea: 'wrists',
        painBefore: 5,
        exercisesTotal: 4,
      ))
          .getOrNull()!;
      final cancelled = (await repo.cancelSession(
        sessionId: s2.id,
        exercisesCompleted: 2,
      ))
          .getOrNull()!;
      expect(cancelled.completedAt, isNull);
      expect(cancelled.exercisesCompleted, 2);
    });

    test('FavouriteRepository toggle creates then soft-deletes', () async {
      final repo = FavouriteRepository(
        favouriteDao: db.favouriteDao,
        getCurrentUserId: () => uid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      expect((await repo.toggle(targetId: 'r1', targetType: 'routine')).getOrNull(), isTrue);
      expect(await repo.watchByType('routine').first, hasLength(1));
      expect((await repo.toggle(targetId: 'r1', targetType: 'routine')).getOrNull(), isFalse);
      expect(await repo.watchByType('routine').first, isEmpty);
    });

    test('ProfileRepository updates profile and delegates acceptDisclaimer',
        () async {
      await db.profileDao.insertProfile(
        UserProfilesCompanion.insert(
          uid: uid,
          userId: uid,
          createdAt: now,
          updatedAt: now,
          displayName: 'Alex',
          workType: 'desk',
          painAreasJson: '[]',
        ),
      );
      final authRepo = AuthRepository(
        authDataSource: _MockAuthDataSource(),
        profileDao: db.profileDao,
      );
      final repo = ProfileRepository(
        profileDao: db.profileDao,
        authRepository: authRepo,
        getCurrentUserId: () => uid,
        syncRequester: syncRequester,
      );

      final res = await repo.update(
        displayName: 'Alex M',
        workType: 'driver',
        painAreas: const ['neck', 'lowerBack'],
        darkModePref: 'dark',
        remindersEnabled: false,
      );
      expect(res, isA<Success<void>>());
      await repo.acceptDisclaimer();
      final p = (await repo.get()).getOrNull()!;
      expect(p.displayName, 'Alex M');
      expect(p.disclaimerAcceptedAt, isNotNull);
    });
  });
}
