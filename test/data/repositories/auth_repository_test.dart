import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';

class _MockAuthDataSource extends Mock implements AuthDataSource {}

void main() {
  late AppDatabase db;
  late _MockAuthDataSource dataSource;
  late AuthRepository repository;

  setUp(() {
    db = AppDatabase.inMemory();
    dataSource = _MockAuthDataSource();
    repository = AuthRepository(
      authDataSource: dataSource,
      profileDao: db.profileDao,
    );
  });

  tearDown(() async {
    await db.close();
  });

  group('AuthRepository.register', () {
    test('creates Firebase user and pending local profile without disclaimer timestamp',
        () async {
      const user = AuthUser(
        uid: 'u1',
        email: 'alex@suvamove.app',
        displayName: 'Alex',
      );
      when(
        () => dataSource.register(
          email: 'alex@suvamove.app',
          password: 'MoveSafe1',
          displayName: 'Alex',
        ),
      ).thenAnswer((_) async => user);

      final result = await repository.register(
        name: 'Alex',
        email: 'alex@suvamove.app',
        password: 'MoveSafe1',
        workType: 'desk',
        disclaimerAccepted: true,
      );

      expect(result, const Success<AuthUser>(user));
      final profile = await db.profileDao.getProfile('u1');
      expect(profile, isNotNull);
      expect(profile!.displayName, 'Alex');
      expect(profile.workType, 'desk');
      expect(profile.painAreasJson, '[]');
      expect(profile.darkModePref, 'system');
      expect(profile.remindersEnabled, isTrue);
      expect(profile.disclaimerAcceptedAt, isNull);
      expect(profile.syncStatus, SyncStatus.pending.value);
    });

    test('returns ValidationFailure without calling data source on invalid input',
        () async {
      final result = await repository.register(
        name: 'A',
        email: 'bad',
        password: 'short',
        workType: '',
        disclaimerAccepted: false,
      );

      expect(result, isA<Failure<AuthUser>>());
      final failure = (result as Failure<AuthUser>).failure;
      expect(failure, isA<ValidationFailure>());
      final fieldErrors = (failure as ValidationFailure).fieldErrors;
      expect(
        fieldErrors.keys,
        containsAll(['name', 'email', 'password', 'workType', 'disclaimer']),
      );
      verifyZeroInteractions(dataSource);
    });
  });

  group('AuthRepository.signIn', () {
    test('creates default local profile on first login when none exists',
        () async {
      const user = AuthUser(
        uid: 'u2',
        email: 'sam@suvamove.app',
        displayName: 'Sam',
      );
      when(
        () => dataSource.signIn(
          email: 'sam@suvamove.app',
          password: 'MoveSafe1',
        ),
      ).thenAnswer((_) async => user);

      final result = await repository.signIn(
        email: 'sam@suvamove.app',
        password: 'MoveSafe1',
      );

      expect(result, const Success<AuthUser>(user));
      final profile = await db.profileDao.getProfile('u2');
      expect(profile, isNotNull);
      expect(profile!.displayName, 'Sam');
      expect(profile.syncStatus, SyncStatus.pending.value);
    });

    test('maps FirebaseAuthException codes to typed AppFailure', () async {
      final cases = <String, Type>{
        'wrong-password': UnauthorizedFailure,
        'user-not-found': NotFoundFailure,
        'invalid-credential': UnauthorizedFailure,
        'email-already-in-use': ConflictFailure,
        'weak-password': ValidationFailure,
        'network-request-failed': NetworkFailure,
        'too-many-requests': ServerFailure,
      };

      for (final entry in cases.entries) {
        when(
          () => dataSource.signIn(
            email: 'sam@suvamove.app',
            password: 'MoveSafe1',
          ),
        ).thenThrow(FirebaseAuthException(code: entry.key));

        final result = await repository.signIn(
          email: 'sam@suvamove.app',
          password: 'MoveSafe1',
        );

        expect(result, isA<Failure<AuthUser>>());
        expect((result as Failure<AuthUser>).failure.runtimeType, entry.value);
      }
    });
  });

  group('AuthRepository.signOut, resetPassword, acceptDisclaimer', () {
    test('signOut and sendPasswordReset delegate and return Success', () async {
      when(() => dataSource.signOut()).thenAnswer((_) async {});
      when(() => dataSource.sendPasswordReset('alex@suvamove.app'))
          .thenAnswer((_) async {});

      expect(await repository.signOut(), const Success<void>(null));
      expect(
        await repository.sendPasswordReset('alex@suvamove.app'),
        const Success<void>(null),
      );
    });

    test('acceptDisclaimer sets disclaimerAcceptedAt on local profile',
        () async {
      const user = AuthUser(
        uid: 'u3',
        email: 'pat@suvamove.app',
        displayName: 'Pat',
      );
      when(
        () => dataSource.register(
          email: 'pat@suvamove.app',
          password: 'MoveSafe1',
          displayName: 'Pat',
        ),
      ).thenAnswer((_) async => user);

      await repository.register(
        name: 'Pat',
        email: 'pat@suvamove.app',
        password: 'MoveSafe1',
        workType: 'student',
        disclaimerAccepted: true,
      );

      final acceptResult = await repository.acceptDisclaimer('u3');
      expect(acceptResult, const Success<void>(null));
      final profile = await db.profileDao.getProfile('u3');
      expect(profile?.disclaimerAcceptedAt, isNotNull);
    });
  });
}
