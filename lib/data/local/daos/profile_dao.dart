import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/local/tables/user_profiles_table.dart';

part 'profile_dao.g.dart';

/// Data access object for [UserProfiles].
@DriftAccessor(tables: [UserProfiles])
class ProfileDao extends DatabaseAccessor<AppDatabase> with _$ProfileDaoMixin {
  /// Creates a [ProfileDao].
  ProfileDao(super.db);

  /// Watches the non-deleted profile for [uid].
  Stream<UserProfile?> watchProfile(String uid) {
    return (select(userProfiles)
          ..where((t) => t.uid.equals(uid) & t.isDeleted.equals(false)))
        .watchSingleOrNull();
  }

  /// Fetches the non-deleted profile for [uid], or `null` if missing.
  Future<UserProfile?> getProfile(String uid) {
    return (select(userProfiles)
          ..where((t) => t.uid.equals(uid) & t.isDeleted.equals(false)))
        .getSingleOrNull();
  }

  /// Inserts a new user profile marked as `pending`.
  Future<int> insertProfile(UserProfilesCompanion profile) {
    return into(userProfiles).insert(
      profile.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing user profile, bumping `updatedAt` and setting `pending`.
  Future<int> updateProfile(UserProfilesCompanion profile) async {
    final uid = profile.uid.value;
    final existing =
        await (select(userProfiles)..where((t) => t.uid.equals(uid)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(userProfiles)..where((t) => t.uid.equals(uid))).write(
      profile.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes the profile for [uid].
  Future<int> softDelete(String uid) async {
    final existing =
        await (select(userProfiles)..where((t) => t.uid.equals(uid)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(userProfiles)..where((t) => t.uid.equals(uid))).write(
      UserProfilesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns all unsynced profiles ordered by `updatedAt` ascending.
  Future<List<UserProfile>> getPending() {
    return (select(userProfiles)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks profile [uid] as `synced`.
  Future<int> markSynced(String uid) {
    return (update(userProfiles)..where((t) => t.uid.equals(uid))).write(
      UserProfilesCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks profile [uid] as `failed` and increments `syncAttempts`.
  Future<int> markFailed(String uid, String error) {
    return (update(userProfiles)..where((t) => t.uid.equals(uid))).write(
      UserProfilesCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: userProfiles.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] using last-write-wins.
  Future<bool> upsertFromRemote(UserProfile remote) async {
    final existing = await (select(userProfiles)
          ..where((t) => t.uid.equals(remote.uid)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(userProfiles).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
