import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/profile_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';

/// Repository coordinating Firebase authentication and local [UserProfiles].
class AuthRepository {
  /// Creates an [AuthRepository].
  AuthRepository({
    required this.authDataSource,
    required this.profileDao,
  });

  /// Authentication data source.
  final AuthDataSource authDataSource;

  /// Local profile DAO.
  final ProfileDao profileDao;

  /// Current authenticated user ID for scoping local Drift rows.
  String? get currentUserId => authDataSource.currentUser?.uid;

  /// Current authenticated user, or `null`.
  AuthUser? get currentUser => authDataSource.currentUser;

  /// Emits authentication state changes.
  Stream<AuthUser?> authStateChanges() => authDataSource.authStateChanges();

  /// Registers a new account, sets display name, and creates a pending local profile.
  Future<Result<AuthUser>> register({
    required String name,
    required String email,
    required String password,
    required String workType,
    required bool disclaimerAccepted,
  }) async {
    final errors = <String, String>{};
    final nameErr = Validators.name(name);
    if (nameErr != null) errors['name'] = nameErr;
    final emailErr = Validators.email(email);
    if (emailErr != null) errors['email'] = emailErr;
    final passwordErr = Validators.password(password);
    if (passwordErr != null) errors['password'] = passwordErr;
    if (workType.trim().isEmpty) {
      errors['workType'] = 'Please select what best describes your day.';
    }
    if (!disclaimerAccepted) {
      errors['disclaimer'] =
          'Please confirm you understand this app is not medical advice.';
    }
    if (errors.isNotEmpty) {
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    try {
      final trimmedName = name.trim();
      final trimmedEmail = email.trim();
      final user = await authDataSource.register(
        email: trimmedEmail,
        password: password,
        displayName: trimmedName,
      );

      final now = DateTime.now().toUtc();
      await profileDao.insertProfile(
        UserProfilesCompanion.insert(
          uid: user.uid,
          userId: user.uid,
          createdAt: now,
          updatedAt: now,
          displayName: trimmedName,
          workType: workType.trim(),
          painAreasJson: '[]',
          darkModePref: const Value('system'),
          remindersEnabled: const Value(true),
          syncStatus: Value(SyncStatus.pending.value),
        ),
      );

      return Success(user);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Signs in and ensures a local [UserProfile] row exists for the user.
  Future<Result<AuthUser>> signIn({
    required String email,
    required String password,
  }) async {
    final errors = <String, String>{};
    final emailErr = Validators.email(email);
    if (emailErr != null) errors['email'] = emailErr;
    final passwordErr =
        Validators.requiredField(password, fieldName: 'Password');
    if (passwordErr != null) errors['password'] = passwordErr;
    if (errors.isNotEmpty) {
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    try {
      final user = await authDataSource.signIn(
        email: email.trim(),
        password: password,
      );

      final existingProfile = await profileDao.getProfile(user.uid);
      if (existingProfile == null) {
        final now = DateTime.now().toUtc();
        await profileDao.insertProfile(
          UserProfilesCompanion.insert(
            uid: user.uid,
            userId: user.uid,
            createdAt: now,
            updatedAt: now,
            displayName: (user.displayName?.trim().isNotEmpty ?? false)
                ? user.displayName!.trim()
                : 'SuvaMove User',
            workType: 'desk',
            painAreasJson: '[]',
            darkModePref: const Value('system'),
            remindersEnabled: const Value(true),
            syncStatus: Value(SyncStatus.pending.value),
          ),
        );
      }

      return Success(user);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Signs out the current user.
  Future<Result<void>> signOut() async {
    try {
      await authDataSource.signOut();
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Re-authenticates the signed-in user with [password].
  Future<Result<void>> reauthenticate(String password) async {
    final user = authDataSource.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      return const Failure(UnauthorizedFailure());
    }
    final passErr = Validators.requiredField(password, fieldName: 'Password');
    if (passErr != null) {
      return Failure(ValidationFailure(fieldErrors: {'password': passErr}));
    }
    try {
      await authDataSource.reauthenticate(
        email: email,
        password: password,
      );
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Permanently deletes the current Firebase Auth user record.
  Future<Result<void>> deleteFirebaseAccount() async {
    try {
      await authDataSource.deleteAccount();
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Sends a password reset email after validating [email].
  Future<Result<void>> sendPasswordReset(String email) async {
    final emailErr = Validators.email(email);
    if (emailErr != null) {
      return Failure(ValidationFailure(fieldErrors: {'email': emailErr}));
    }

    try {
      await authDataSource.sendPasswordReset(email.trim());
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Records medical disclaimer acceptance on the local profile.
  Future<Result<void>> acceptDisclaimer(String uid) async {
    try {
      final now = DateTime.now().toUtc();
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          disclaimerAcceptedAt: Value(now),
        ),
      );
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }
}
