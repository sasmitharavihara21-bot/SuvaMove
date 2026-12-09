import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/profile_dao.dart';
import 'package:suvamove/data/repositories/auth_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';

/// Offline-first repository for the signed-in user's profile and preferences.
class ProfileRepository {
  /// Creates a [ProfileRepository].
  ProfileRepository({
    required this.profileDao,
    required this.authRepository,
    required this.getCurrentUserId,
    required this.syncRequester,
  });

  /// Local Drift DAO.
  final ProfileDao profileDao;

  /// Auth repository reused for disclaimer acceptance.
  final AuthRepository authRepository;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches the current user's non-deleted [UserProfile].
  Stream<UserProfile?> watch() {
    final uid = _uid();
    if (uid == null) return Stream<UserProfile?>.value(null);
    return profileDao.watchProfile(uid);
  }

  /// Fetches the current user's non-deleted [UserProfile].
  Future<Result<UserProfile?>> get() async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    try {
      return Success(await profileDao.getProfile(uid));
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Validates and updates profile preferences, marking `pending` and requesting sync.
  Future<Result<void>> update({
    required String displayName,
    required String workType,
    required List<String> painAreas,
    required String darkModePref,
    required bool remindersEnabled,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final errors = <String, String>{};
    final nameErr = Validators.name(displayName);
    if (nameErr != null) errors['displayName'] = nameErr;
    final workErr = Validators.requiredField(workType, fieldName: 'Work type');
    if (workErr != null) errors['workType'] = workErr;
    if (darkModePref != 'system' &&
        darkModePref != 'light' &&
        darkModePref != 'dark') {
      errors['darkModePref'] = 'Theme preference must be system, light, or dark.';
    }
    if (errors.isNotEmpty) {
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          displayName: Value(displayName.trim()),
          workType: Value(workType.trim()),
          painAreasJson: Value(jsonEncode(painAreas)),
          darkModePref: Value(darkModePref),
          remindersEnabled: Value(remindersEnabled),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Records medical disclaimer acceptance by reusing [AuthRepository] and requests sync.
  Future<Result<void>> acceptDisclaimer() async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    final res = await authRepository.acceptDisclaimer(uid);
    if (res.isSuccess) {
      syncRequester.requestSync();
    }
    return res;
  }

  /// Saves all onboarding fields (`displayName`, `workType`, `painAreas`,
  /// `remindersEnabled`, and `disclaimerAcceptedAt`) in a single local write.
  Future<Result<void>> completeOnboarding({
    required String displayName,
    required String workType,
    required List<String> painAreas,
    required bool remindersEnabled,
    DateTime? acceptedAt,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final errors = <String, String>{};
    final nameErr = Validators.name(displayName);
    if (nameErr != null) errors['displayName'] = nameErr;
    final resolvedWorkType = workType.trim().isEmpty ? 'other' : workType.trim();
    if (errors.isNotEmpty) {
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    try {
      final now = (acceptedAt ?? DateTime.now()).toUtc();
      final existing = await profileDao.getProfile(uid);
      if (existing == null) {
        await profileDao.insertProfile(
          UserProfilesCompanion.insert(
            uid: uid,
            userId: uid,
            createdAt: now,
            updatedAt: now,
            displayName: displayName.trim(),
            workType: resolvedWorkType,
            painAreasJson: jsonEncode(painAreas),
            darkModePref: const Value('system'),
            remindersEnabled: Value(remindersEnabled),
            disclaimerAcceptedAt: Value(now),
          ),
        );
      } else {
        await profileDao.updateProfile(
          UserProfilesCompanion(
            uid: Value(uid),
            displayName: Value(displayName.trim()),
            workType: Value(resolvedWorkType),
            painAreasJson: Value(jsonEncode(painAreas)),
            remindersEnabled: Value(remindersEnabled),
            disclaimerAcceptedAt: Value(now),
          ),
        );
      }
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates only the user's [displayName] (validated 2–50 chars).
  Future<Result<void>> updateDisplayName(String displayName) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    final nameErr = Validators.name(displayName);
    if (nameErr != null) {
      return Failure(ValidationFailure(fieldErrors: {'displayName': nameErr}));
    }
    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          displayName: Value(displayName.trim()),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates only the user's [workType].
  Future<Result<void>> updateWorkType(String workType) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    final workErr = Validators.requiredField(workType, fieldName: 'Work type');
    if (workErr != null) {
      return Failure(ValidationFailure(fieldErrors: {'workType': workErr}));
    }
    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          workType: Value(workType.trim()),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates only the user's usual [painAreas] list.
  Future<Result<void>> updatePainAreas(List<String> painAreas) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          painAreasJson: Value(jsonEncode(painAreas)),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates only the user's [darkModePref] (`system`, `light`, or `dark`).
  Future<Result<void>> updateDarkModePref(String darkModePref) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    if (darkModePref != 'system' &&
        darkModePref != 'light' &&
        darkModePref != 'dark') {
      return const Failure(
        ValidationFailure(
          fieldErrors: {
            'darkModePref': 'Theme preference must be system, light, or dark.',
          },
        ),
      );
    }
    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          darkModePref: Value(darkModePref),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates only the user's [remindersEnabled] preference.
  Future<Result<void>> updateRemindersEnabled(bool remindersEnabled) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    try {
      await profileDao.updateProfile(
        UserProfilesCompanion(
          uid: Value(uid),
          remindersEnabled: Value(remindersEnabled),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }
}
