import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/pain_dao.dart';
import 'package:suvamove/data/local/daos/profile_dao.dart';
import 'package:suvamove/data/local/daos/session_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

class _MockAuthDataSource extends Mock implements AuthDataSource {}

class _MockProfileDao extends Mock implements ProfileDao {}

class _MockPainDao extends Mock implements PainDao {}

class _MockSessionDao extends Mock implements SessionDao {}

class _CountingSyncRequester implements SyncRequester {
  int count = 0;

  @override
  void requestSync() {
    count++;
  }
}

extension _ResultTestX<T> on Result<T> {
  T? get valueOrNull => getOrNull();
  AppFailure? get failureOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final failure) => failure,
      };
}

void main() {
  setUpAll(() {
    registerFallbackValue(const UserProfilesCompanion());
    registerFallbackValue(const PainEntriesCompanion());
    registerFallbackValue(const SessionLogsCompanion());
  });

  group('ProfileRepository coverage', () {
    late AppDatabase db;
    late ProfileDao dao;
    late _MockAuthDataSource authSource;
    late AuthRepository authRepo;
    late _CountingSyncRequester syncRequester;
    String? currentUid;

    setUp(() {
      db = AppDatabase.inMemory();
      dao = ProfileDao(db);
      authSource = _MockAuthDataSource();
      authRepo = AuthRepository(authDataSource: authSource, profileDao: dao);
      syncRequester = _CountingSyncRequester();
      currentUid = 'user-1';
    });

    tearDown(() async {
      await db.close();
    });

    ProfileRepository makeRepo({ProfileDao? overrideDao}) => ProfileRepository(
          profileDao: overrideDao ?? dao,
          authRepository: authRepo,
          getCurrentUserId: () => currentUid,
          syncRequester: syncRequester,
        );

    test('watch and get handle unauthenticated and authenticated states',
        () async {
      final repo = makeRepo();
      currentUid = null;

      expect(await repo.watch().first, isNull);
      final unauthGet = await repo.get();
      expect(unauthGet.failureOrNull, isA<UnauthorizedFailure>());

      currentUid = 'user-1';
      await repo.completeOnboarding(
        displayName: 'Anush',
        workType: 'desk',
        painAreas: ['neck'],
        remindersEnabled: true,
        acceptedAt: DateTime.utc(2026, 3, 1),
      );

      final loaded = await repo.get();
      expect(loaded.valueOrNull?.displayName, 'Anush');
      expect((await repo.watch().first)?.workType, 'desk');
    });

    test('completeOnboarding inserts new profile and updates existing profile',
        () async {
      final repo = makeRepo();

      currentUid = null;
      final unauth = await repo.completeOnboarding(
        displayName: 'Anush',
        workType: 'desk',
        painAreas: ['neck'],
        remindersEnabled: true,
      );
      expect(unauth.failureOrNull, isA<UnauthorizedFailure>());

      currentUid = 'user-1';
      final invalid = await repo.completeOnboarding(
        displayName: '',
        workType: '',
        painAreas: const [],
        remindersEnabled: false,
      );
      expect(invalid.failureOrNull, isA<ValidationFailure>());

      // Insert path with empty workType defaulting to 'other'.
      final inserted = await repo.completeOnboarding(
        displayName: '  Anush  ',
        workType: '   ',
        painAreas: const ['neck', 'shoulders'],
        remindersEnabled: false,
        acceptedAt: DateTime.utc(2026, 3, 1, 10),
      );
      expect(inserted.isSuccess, isTrue);
      expect(syncRequester.count, 1);

      var profile = (await repo.get()).valueOrNull!;
      expect(profile.displayName, 'Anush');
      expect(profile.workType, 'other');
      expect(jsonDecode(profile.painAreasJson), ['neck', 'shoulders']);
      expect(profile.remindersEnabled, isFalse);

      // Update path when profile already exists.
      final updated = await repo.completeOnboarding(
        displayName: 'Anush Updated',
        workType: 'standing',
        painAreas: const ['lower_back'],
        remindersEnabled: true,
        acceptedAt: DateTime.utc(2026, 3, 2, 12),
      );
      expect(updated.isSuccess, isTrue);
      expect(syncRequester.count, 2);

      profile = (await repo.get()).valueOrNull!;
      expect(profile.displayName, 'Anush Updated');
      expect(profile.workType, 'standing');
      expect(jsonDecode(profile.painAreasJson), ['lower_back']);
      expect(profile.remindersEnabled, isTrue);
    });

    test('update and granular preference setters validate and persist',
        () async {
      final repo = makeRepo();
      await repo.completeOnboarding(
        displayName: 'Anush',
        workType: 'desk',
        painAreas: const ['neck'],
        remindersEnabled: true,
        acceptedAt: DateTime.utc(2026, 3, 1),
      );

      // Invalid update fields.
      final badUpdate = await repo.update(
        displayName: '',
        workType: '',
        painAreas: const [],
        darkModePref: 'sepia',
        remindersEnabled: true,
      );
      final badUpdateErr = badUpdate.failureOrNull as ValidationFailure;
      expect(badUpdateErr.fieldErrors.keys,
          containsAll(['displayName', 'workType', 'darkModePref']));

      // Valid update.
      final goodUpdate = await repo.update(
        displayName: 'Anush K',
        workType: 'driving',
        painAreas: const ['wrists'],
        darkModePref: 'light',
        remindersEnabled: false,
      );
      expect(goodUpdate.isSuccess, isTrue);

      // Granular setters: validation + valid updates.
      expect(
        (await repo.updateDisplayName('')).failureOrNull,
        isA<ValidationFailure>(),
      );
      expect((await repo.updateDisplayName('Maya')).isSuccess, isTrue);

      expect(
        (await repo.updateWorkType('  ')).failureOrNull,
        isA<ValidationFailure>(),
      );
      expect((await repo.updateWorkType('lifting')).isSuccess, isTrue);

      expect(
        (await repo.updatePainAreas(const ['knees', 'ankles'])).isSuccess,
        isTrue,
      );

      expect(
        (await repo.updateDarkModePref('auto')).failureOrNull,
        isA<ValidationFailure>(),
      );
      expect((await repo.updateDarkModePref('dark')).isSuccess, isTrue);
      expect((await repo.updateRemindersEnabled(true)).isSuccess, isTrue);

      final profile = (await repo.get()).valueOrNull!;
      expect(profile.displayName, 'Maya');
      expect(profile.workType, 'lifting');
      expect(jsonDecode(profile.painAreasJson), ['knees', 'ankles']);
      expect(profile.darkModePref, 'dark');
      expect(profile.remindersEnabled, isTrue);

      // Unauthenticated checks for all setters + acceptDisclaimer.
      currentUid = null;
      expect((await repo.update(
        displayName: 'A',
        workType: 'desk',
        painAreas: const [],
        darkModePref: 'system',
        remindersEnabled: true,
      )).failureOrNull, isA<UnauthorizedFailure>());
      expect((await repo.acceptDisclaimer()).failureOrNull,
          isA<UnauthorizedFailure>());
      expect((await repo.updateDisplayName('A')).failureOrNull,
          isA<UnauthorizedFailure>());
      expect((await repo.updateWorkType('desk')).failureOrNull,
          isA<UnauthorizedFailure>());
      expect((await repo.updatePainAreas(const [])).failureOrNull,
          isA<UnauthorizedFailure>());
      expect((await repo.updateDarkModePref('dark')).failureOrNull,
          isA<UnauthorizedFailure>());
      expect((await repo.updateRemindersEnabled(false)).failureOrNull,
          isA<UnauthorizedFailure>());
    });

    test('acceptDisclaimer succeeds and DAO errors map to AppFailure',
        () async {
      final repo = makeRepo();
      await repo.completeOnboarding(
        displayName: 'Anush',
        workType: 'desk',
        painAreas: const [],
        remindersEnabled: true,
      );
      final beforeCount = syncRequester.count;
      final res = await repo.acceptDisclaimer();
      expect(res.isSuccess, isTrue);
      expect(syncRequester.count, beforeCount + 1);

      final mockDao = _MockProfileDao();
      when(() => mockDao.getProfile(any())).thenThrow(StateError('db crash'));
      when(() => mockDao.updateProfile(any())).thenThrow(StateError('db crash'));

      final errRepo = makeRepo(overrideDao: mockDao);
      expect((await errRepo.get()).failureOrNull, isA<AppFailure>());
      expect(
        (await errRepo.update(
          displayName: 'Anush',
          workType: 'desk',
          painAreas: const [],
          darkModePref: 'dark',
          remindersEnabled: true,
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect(
        (await errRepo.completeOnboarding(
          displayName: 'Anush',
          workType: 'desk',
          painAreas: const [],
          remindersEnabled: true,
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect((await errRepo.updateDisplayName('Anush')).failureOrNull,
          isA<AppFailure>());
      expect((await errRepo.updateWorkType('desk')).failureOrNull,
          isA<AppFailure>());
      expect((await errRepo.updatePainAreas(const ['neck'])).failureOrNull,
          isA<AppFailure>());
      expect((await errRepo.updateDarkModePref('dark')).failureOrNull,
          isA<AppFailure>());
      expect((await errRepo.updateRemindersEnabled(true)).failureOrNull,
          isA<AppFailure>());
    });
  });

  group('SessionRepository coverage', () {
    late AppDatabase db;
    late SessionDao dao;
    late _CountingSyncRequester syncRequester;
    String? currentUid;
    var now = DateTime.utc(2026, 3, 10, 9, 0);

    setUp(() {
      db = AppDatabase.inMemory();
      dao = SessionDao(db);
      syncRequester = _CountingSyncRequester();
      currentUid = 'user-1';
      now = DateTime.utc(2026, 3, 10, 9, 0);
    });

    tearDown(() async {
      await db.close();
    });

    SessionRepository makeRepo({SessionDao? overrideDao}) => SessionRepository(
          sessionDao: overrideDao ?? dao,
          getCurrentUserId: () => currentUid,
          uuid: const Uuid(),
          clock: () => now,
          syncRequester: syncRequester,
        );

    test('streams, lifecycle transitions, extendSession, and errors', () async {
      final repo = makeRepo();

      currentUid = null;
      expect(
        await repo
            .watchByDateRange(
              from: DateTime.utc(2026, 3, 1),
              to: DateTime.utc(2026, 3, 31),
            )
            .first,
        isEmpty,
      );
      expect(await repo.watchRecent(limit: 5).first, isEmpty);
      expect(
        (await repo.startSession(
          routineId: 'r1',
          bodyArea: 'neck',
          painBefore: 5,
          exercisesTotal: 3,
        ))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repo.completeSession(
          sessionId: 's1',
          painAfter: 3,
          exercisesCompleted: 3,
        ))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repo.extendSession(sessionId: 's1', exercisesTotal: 6))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repo.cancelSession(sessionId: 's1', exercisesCompleted: 1))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );

      currentUid = 'user-1';
      expect(
        (await repo.startSession(
          routineId: 'r1',
          bodyArea: '   ',
          painBefore: 12,
          exercisesTotal: -1,
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.completeSession(
          sessionId: 'missing',
          painAfter: 11,
          exercisesCompleted: -1,
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.completeSession(
          sessionId: 'missing',
          painAfter: 3,
          exercisesCompleted: 2,
        ))
            .failureOrNull,
        isA<NotFoundFailure>(),
      );
      expect(
        (await repo.extendSession(sessionId: 'missing', exercisesTotal: 6))
            .failureOrNull,
        isA<NotFoundFailure>(),
      );
      expect(
        (await repo.cancelSession(sessionId: 'missing', exercisesCompleted: -1))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.cancelSession(sessionId: 'missing', exercisesCompleted: 1))
            .failureOrNull,
        isA<NotFoundFailure>(),
      );

      // Start and complete session, then extend it.
      final started = await repo.startSession(
        routineId: null,
        bodyArea: 'neck',
        painBefore: 6,
        exercisesTotal: 3,
      );
      final session = started.valueOrNull!;
      expect(session.completedAt, isNull);

      now = now.add(const Duration(minutes: 3));
      final completed = await repo.completeSession(
        sessionId: session.id,
        painAfter: 3,
        exercisesCompleted: 3,
        skippedExerciseIds: const ['ex_2'],
      );
      expect(completed.valueOrNull?.completedAt, isNotNull);
      expect(completed.valueOrNull?.painAfter, 3);

      now = now.add(const Duration(minutes: 1));
      final extended = await repo.extendSession(
        sessionId: session.id,
        exercisesTotal: 6,
      );
      expect(extended.valueOrNull?.exercisesTotal, 6);
      expect(extended.valueOrNull?.syncStatus, SyncStatus.pending.value);

      final recent = await repo.watchRecent(limit: 5).first;
      expect(recent.map((e) => e.id), [session.id]);

      final byRange = await repo
          .watchByDateRange(
            from: DateTime.utc(2026, 3, 1),
            to: DateTime.utc(2026, 3, 31),
          )
          .first;
      expect(byRange.length, 1);

      // Start another and cancel it.
      final started2 = await repo.startSession(
        routineId: null,
        bodyArea: 'neck',
        painBefore: 4,
        exercisesTotal: 4,
      );
      final cancelled = await repo.cancelSession(
        sessionId: started2.valueOrNull!.id,
        exercisesCompleted: 2,
      );
      expect(cancelled.valueOrNull?.completedAt, isNull);
      expect(cancelled.valueOrNull?.exercisesCompleted, 2);

      // DAO exception mapping.
      final mockDao = _MockSessionDao();
      when(() => mockDao.insertSession(any())).thenThrow(StateError('fail'));
      when(() => mockDao.sessionLogs).thenThrow(StateError('fail'));
      final errRepo = makeRepo(overrideDao: mockDao);
      expect(
        (await errRepo.startSession(
          routineId: 'r1',
          bodyArea: 'neck',
          painBefore: 4,
          exercisesTotal: 3,
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect(
        (await errRepo.completeSession(
          sessionId: 's1',
          painAfter: 3,
          exercisesCompleted: 3,
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect(
        (await errRepo.extendSession(sessionId: 's1', exercisesTotal: 6))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect(
        (await errRepo.cancelSession(sessionId: 's1', exercisesCompleted: 1))
            .failureOrNull,
        isA<AppFailure>(),
      );
    });
  });

  group('PainRepository & AuthRepository coverage', () {
    late AppDatabase db;
    late PainDao painDao;
    late ProfileDao profileDao;
    late _MockAuthDataSource authSource;
    late _CountingSyncRequester syncRequester;
    String? currentUid;
    var now = DateTime.utc(2026, 3, 10, 12, 0);

    setUp(() {
      db = AppDatabase.inMemory();
      painDao = PainDao(db);
      profileDao = ProfileDao(db);
      authSource = _MockAuthDataSource();
      syncRequester = _CountingSyncRequester();
      currentUid = 'user-1';
      now = DateTime.utc(2026, 3, 10, 12, 0);
    });

    tearDown(() async {
      await db.close();
    });

    test('PainRepository unauth streams, update/delete/restore, and DAO errors',
        () async {
      final repo = PainRepository(
        painDao: painDao,
        getCurrentUserId: () => currentUid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );

      currentUid = null;
      expect(await repo.watchAll().first, isEmpty);
      expect(await repo.watchByArea('neck').first, isEmpty);
      expect(await repo.watchLatestPerArea().first, isEmpty);
      expect((await repo.search()).failureOrNull, isA<UnauthorizedFailure>());
      expect(
        (await repo.create(
          bodyArea: 'neck',
          side: 'both',
          painLevel: 5,
          painType: 'ache',
        ))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect(
        (await repo.update(
          id: 'p1',
          bodyArea: 'neck',
          side: 'both',
          painLevel: 5,
          painType: 'ache',
        ))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
      expect((await repo.softDelete('p1')).failureOrNull,
          isA<UnauthorizedFailure>());
      expect(
          (await repo.restore('p1')).failureOrNull, isA<UnauthorizedFailure>());

      currentUid = 'user-1';
      // Validation error on future loggedAt & empty fields.
      final invalid = await repo.create(
        bodyArea: '',
        side: '',
        painLevel: 99,
        painType: '',
        loggedAt: now.add(const Duration(minutes: 5)),
      );
      expect(invalid.failureOrNull, isA<ValidationFailure>());

      final created = await repo.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: 6,
        painType: 'stiff',
        note: '   ',
        triggers: const ['long_sitting'],
      );
      final id = created.valueOrNull!;
      expect((await repo.watchByArea('neck').first).length, 1);
      expect((await repo.search(bodyArea: 'neck')).valueOrNull?.length, 1);

      final badUpdate = await repo.update(
        id: id,
        bodyArea: 'neck',
        side: 'both',
        painLevel: -1,
        painType: 'stiff',
      );
      expect(badUpdate.failureOrNull, isA<ValidationFailure>());

      final goodUpdate = await repo.update(
        id: id,
        bodyArea: 'neck',
        side: 'left',
        painLevel: 4,
        painType: 'ache',
        note: 'Better',
        triggers: const ['stress'],
      );
      expect(goodUpdate.isSuccess, isTrue);

      expect((await repo.softDelete(id)).isSuccess, isTrue);
      expect(await repo.watchAll().first, isEmpty);
      expect((await repo.restore(id)).isSuccess, isTrue);
      expect((await repo.watchAll().first).length, 1);

      final mockPainDao = _MockPainDao();
      when(() => mockPainDao.updateEntry(any())).thenThrow(StateError('fail'));
      when(() => mockPainDao.softDelete(any())).thenThrow(StateError('fail'));
      when(() => mockPainDao.restore(any())).thenThrow(StateError('fail'));
      final errRepo = PainRepository(
        painDao: mockPainDao,
        getCurrentUserId: () => 'user-1',
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: syncRequester,
      );
      expect(
        (await errRepo.update(
          id: id,
          bodyArea: 'neck',
          side: 'both',
          painLevel: 3,
          painType: 'ache',
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );
      expect((await errRepo.softDelete(id)).failureOrNull, isA<AppFailure>());
      expect((await errRepo.restore(id)).failureOrNull, isA<AppFailure>());
    });

    test('AuthRepository error branches and validation', () async {
      final repo = AuthRepository(
        authDataSource: authSource,
        profileDao: profileDao,
      );

      // Register validation & error catch.
      expect(
        (await repo.register(
          name: '',
          email: 'bad',
          password: '12',
          workType: '',
          disclaimerAccepted: false,
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      when(() => authSource.register(
            email: any(named: 'email'),
            password: any(named: 'password'),
            displayName: any(named: 'displayName'),
          )).thenThrow(StateError('firebase error'));
      expect(
        (await repo.register(
          name: 'Anush',
          email: 'anush@example.com',
          password: 'Password123!',
          workType: 'desk',
          disclaimerAccepted: true,
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );

      // SignIn validation & error catch.
      expect(
        (await repo.signIn(email: 'bad', password: '')).failureOrNull,
        isA<ValidationFailure>(),
      );
      when(() => authSource.signIn(
            email: any(named: 'email'),
            password: any(named: 'password'),
          )).thenThrow(StateError('auth failed'));
      expect(
        (await repo.signIn(
          email: 'anush@example.com',
          password: 'Password123!',
        ))
            .failureOrNull,
        isA<AppFailure>(),
      );

      // Reauthenticate unauthenticated, validation, success, error.
      when(() => authSource.currentUser).thenReturn(null);
      expect((await repo.reauthenticate('secret')).failureOrNull,
          isA<UnauthorizedFailure>());

      when(() => authSource.currentUser).thenReturn(
        const AuthUser(uid: 'u1', email: 'u1@example.com', displayName: 'U1'),
      );
      expect((await repo.reauthenticate('')).failureOrNull,
          isA<ValidationFailure>());
      when(() => authSource.reauthenticate(
            email: any(named: 'email'),
            password: any(named: 'password'),
          )).thenAnswer((_) async {});
      expect((await repo.reauthenticate('secret')).isSuccess, isTrue);
      when(() => authSource.reauthenticate(
            email: any(named: 'email'),
            password: any(named: 'password'),
          )).thenThrow(StateError('wrong pass'));
      expect((await repo.reauthenticate('secret')).failureOrNull,
          isA<AppFailure>());

      // SignOut, deleteFirebaseAccount, sendPasswordReset, acceptDisclaimer errors.
      when(() => authSource.signOut()).thenThrow(StateError('signout fail'));
      expect((await repo.signOut()).failureOrNull, isA<AppFailure>());

      when(() => authSource.deleteAccount())
          .thenThrow(StateError('delete fail'));
      expect((await repo.deleteFirebaseAccount()).failureOrNull,
          isA<AppFailure>());

      expect((await repo.sendPasswordReset('not-an-email')).failureOrNull,
          isA<ValidationFailure>());
      when(() => authSource.sendPasswordReset(any()))
          .thenThrow(StateError('reset fail'));
      expect((await repo.sendPasswordReset('u1@example.com')).failureOrNull,
          isA<AppFailure>());

      final mockProfileDao = _MockProfileDao();
      when(() => mockProfileDao.updateProfile(any()))
          .thenThrow(StateError('db fail'));
      final errAuthRepo = AuthRepository(
        authDataSource: authSource,
        profileDao: mockProfileDao,
      );
      expect((await errAuthRepo.acceptDisclaimer('u1')).failureOrNull,
          isA<AppFailure>());
    });
  });
}
