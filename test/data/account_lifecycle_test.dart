import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/favourite_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/data/services/account_deletion_service.dart';
import 'package:suvamove/data/services/logout_policy.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/uuid.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('LogoutPolicy', () {
    test('attempts final sync when online with pending changes then signs out',
        () async {
      final events = <String>[];
      final policy = LogoutPolicy(
        isConnected: () async => true,
        getPendingCount: () async => 3,
        syncNow: () async {
          events.add('syncNow');
          return const Success(
            SyncSummary(
              pushed: 3,
              pulled: 0,
              conflictsResolved: 0,
              failed: 0,
              duration: Duration.zero,
            ),
          );
        },
        cancelReminders: () async {
          events.add('cancelReminders');
          return const Success(null);
        },
        stopSync: () => events.add('stopSync'),
        signOut: () async {
          events.add('signOut');
          return const Success(null);
        },
      );

      final outcome = await policy.execute();
      expect(outcome, isA<LogoutCompleted>());
      expect(events, ['syncNow', 'cancelReminders', 'stopSync', 'signOut']);
    });

    test('warns when offline with pending changes until confirmed', () async {
      var signedOut = false;
      final policy = LogoutPolicy(
        isConnected: () async => false,
        getPendingCount: () async => 2,
        syncNow: () async => const Failure(NetworkFailure()),
        cancelReminders: () async => const Success(null),
        stopSync: () {},
        signOut: () async {
          signedOut = true;
          return const Success(null);
        },
      );

      final first = await policy.execute();
      expect(first, isA<LogoutNeedsOfflineConfirmation>());
      final warning = first as LogoutNeedsOfflineConfirmation;
      expect(warning.pendingCount, 2);
      expect(
        warning.warningMessage,
        contains('You have 2 changes that are not synced yet.'),
      );
      expect(signedOut, isFalse);

      final confirmed = await policy.execute(confirmOfflinePending: true);
      expect(confirmed, isA<LogoutCompleted>());
      expect(signedOut, isTrue);
    });
  });

  group('AccountDeletionService', () {
    test(
        'deletes every remote collection, local data, auth user, and handles requires-recent-login + step failures',
        () async {
      final deletedCollections = <String>[];
      var localDeletedFor = '';
      var reauthedWith = '';
      var signedOut = false;
      var failRemote = false;
      var requireRecentLogin = true;

      final service = AccountDeletionService(
        cancelNotifications: () async => const Success(null),
        stopSync: () {},
        remoteCollectionsForUid: (uid) => {
          for (final c in AccountDeletionService.collectionOrder)
            c: () async {
              if (failRemote && c == 'pain_entries') {
                return const Failure(NetworkFailure());
              }
              deletedCollections.add('$uid:$c');
              return const Success(1);
            },
        },
        deleteLocalUserData: (uid) async {
          localDeletedFor = uid;
        },
        deleteAuthAccount: () async {
          if (requireRecentLogin) {
            return const Failure(RequiresRecentLoginFailure());
          }
          return const Success(null);
        },
        reauthenticate: (password) async {
          reauthedWith = password;
          requireRecentLogin = false;
          return const Success(null);
        },
        signOut: () async {
          signedOut = true;
          return const Success(null);
        },
      );

      // 1. Remote failure stops early and surfaces AppFailure.
      failRemote = true;
      final remoteFailRes = await service.deleteAccount(uid: 'u1');
      expect(remoteFailRes.isFailure, isTrue);
      expect(localDeletedFor, isEmpty);
      expect(signedOut, isFalse);

      // 2. Remote succeeds, auth requires recent login -> surfaces RequiresRecentLoginFailure.
      failRemote = false;
      deletedCollections.clear();
      final recentLoginRes = await service.deleteAccount(uid: 'u1');
      expect(recentLoginRes.isFailure, isTrue);
      recentLoginRes.fold(
        onSuccess: (_) => fail('Expected failure'),
        onFailure: (f) => expect(f, isA<RequiresRecentLoginFailure>()),
      );
      expect(
        deletedCollections.length,
        AccountDeletionService.collectionOrder.length,
      );
      expect(signedOut, isFalse);

      // 3. Retry with password re-authenticates and finishes deletion.
      deletedCollections.clear();
      final finalRes =
          await service.deleteAccount(uid: 'u1', password: 'Password123');
      expect(finalRes.isSuccess, isTrue);
      expect(reauthedWith, 'Password123');
      expect(
        deletedCollections.length,
        AccountDeletionService.collectionOrder.length,
      );
      expect(localDeletedFor, 'u1');
      expect(signedOut, isTrue);
    });
  });

  group('Multi-user data isolation and deleteAllForUser', () {
    test('user A rows are never returned for user B and deleteAllForUser scopes to user A',
        () async {
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final seedRes = await SeedService(db).seed();
      expect(seedRes.isSuccess, isTrue);

      var activeUid = 'user_a';
      final now = DateTime.utc(2026, 5, 10, 10, 0);
      const uuid = Uuid();
      const syncReq = NoOpSyncRequester();

      final painRepo = PainRepository(
        painDao: db.painDao,
        getCurrentUserId: () => activeUid,
        uuid: uuid,
        clock: () => now,
        syncRequester: syncReq,
      );
      final routineRepo = RoutineRepository(
        db: db,
        getCurrentUserId: () => activeUid,
        uuid: uuid,
        clock: () => now,
        syncRequester: syncReq,
      );
      final breakRepo = BreakRepository(
        breakDao: db.breakDao,
        getCurrentUserId: () => activeUid,
        uuid: uuid,
        clock: () => now,
        syncRequester: syncReq,
      );
      final sessionRepo = SessionRepository(
        sessionDao: db.sessionDao,
        getCurrentUserId: () => activeUid,
        uuid: uuid,
        clock: () => now,
        syncRequester: syncReq,
      );
      final favRepo = FavouriteRepository(
        favouriteDao: db.favouriteDao,
        getCurrentUserId: () => activeUid,
        uuid: uuid,
        clock: () => now,
        syncRequester: syncReq,
      );
      final profileRepo = ProfileRepository(
        profileDao: db.profileDao,
        authRepository: _MockAuthRepository(),
        getCurrentUserId: () => activeUid,
        syncRequester: syncReq,
      );

      // Populate data for User A
      await profileRepo.completeOnboarding(
        displayName: 'Alice',
        workType: 'desk',
        painAreas: ['neck'],
        remindersEnabled: true,
        acceptedAt: now,
      );
      await painRepo.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: 5,
        painType: 'stiff',
      );
      final exercises = await db.exerciseDao.getAll();
      final rRes = await routineRepo.create(
        name: 'Alice Custom',
        targetArea: 'neck',
        level: 'beginner',
        items: [
          RoutineItemInput(
            exerciseId: exercises.first.id,
            durationSeconds: 30,
          ),
        ],
      );
      final aliceRoutineId = (rRes as Success<String>).value;
      await breakRepo.create(
        label: 'Alice Break',
        intervalMinutes: 45,
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        daysMask: 0x1F,
      );
      await sessionRepo.startSession(
        bodyArea: 'neck',
        painBefore: 5,
        exercisesTotal: 1,
      );
      await favRepo.toggle(targetType: 'routine', targetId: aliceRoutineId);

      // Switch to User B -> must see ZERO User A rows (only presets for routines)
      activeUid = 'user_b';
      expect(await painRepo.watchAll().first, isEmpty);
      expect(await breakRepo.watchAll().first, isEmpty);
      expect(await sessionRepo.watchRecent().first, isEmpty);
      expect(await favRepo.watchByType('routine').first, isEmpty);
      expect((await profileRepo.get() as Success<UserProfile?>).value, isNull);

      final userBRoutines = await routineRepo.watchAll().first;
      expect(userBRoutines.any((r) => r.id == aliceRoutineId), isFalse);
      expect(userBRoutines.every((r) => r.isPreset), isTrue);
      expect(await routineRepo.watchById(aliceRoutineId).first, isNull);

      // Create a row for User B, then deleteAllForUser('user_a')
      await db.profileDao.insertProfile(
        UserProfilesCompanion.insert(
          uid: 'user_b',
          userId: 'user_b',
          createdAt: now,
          updatedAt: now,
          displayName: 'Bob',
          workType: 'student',
          painAreasJson: '[]',
          disclaimerAcceptedAt: Value(now),
        ),
      );

      await db.deleteAllForUser('user_a');

      // User A is wiped; User B and presets remain intact.
      expect(await db.profileDao.getProfile('user_a'), isNull);
      expect(await db.profileDao.getProfile('user_b'), isNotNull);
      activeUid = 'user_a';
      expect(await painRepo.watchAll().first, isEmpty);
      expect((await routineRepo.watchAll().first).length, 8); // 8 presets preserved
    });
  });
}
