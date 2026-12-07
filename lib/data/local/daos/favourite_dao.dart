import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/favourites_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

part 'favourite_dao.g.dart';

/// Data access object for [Favourites].
@DriftAccessor(tables: [Favourites])
class FavouriteDao extends DatabaseAccessor<AppDatabase>
    with _$FavouriteDaoMixin {
  /// Creates a [FavouriteDao].
  FavouriteDao(super.db);

  /// Watches all non-deleted favourites for [userId].
  Stream<List<Favourite>> watchAll(String userId) {
    return (select(favourites)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Watches non-deleted favourites for [userId] filtered by [targetType].
  Stream<List<Favourite>> watchByType(String userId, String targetType) {
    return (select(favourites)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                t.targetType.equals(targetType),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  /// Returns non-deleted favourites for [userId] filtered by [targetType].
  Future<List<Favourite>> getByType(String userId, String targetType) {
    return (select(favourites)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                t.targetType.equals(targetType),
          )
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .get();
  }

  /// Inserts a new favourite marked as `pending`.
  Future<int> insertFavourite(FavouritesCompanion favourite) {
    return into(favourites).insert(
      favourite.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing favourite, bumping `updatedAt` and setting `pending`.
  Future<int> updateFavourite(FavouritesCompanion favourite) async {
    final id = favourite.id.value;
    final existing =
        await (select(favourites)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(favourites)..where((t) => t.id.equals(id))).write(
      favourite.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a favourite by [id].
  Future<int> softDelete(String id) async {
    final existing =
        await (select(favourites)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(favourites)..where((t) => t.id.equals(id))).write(
      FavouritesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns all unsynced favourites ordered by `updatedAt` ascending.
  Future<List<Favourite>> getPending() {
    return (select(favourites)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks [id] as `synced`.
  Future<int> markSynced(String id) {
    return (update(favourites)..where((t) => t.id.equals(id))).write(
      FavouritesCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks [id] as `failed` and increments `syncAttempts`.
  Future<int> markFailed(String id, String error) {
    return (update(favourites)..where((t) => t.id.equals(id))).write(
      FavouritesCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: favourites.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] using last-write-wins.
  Future<bool> upsertFromRemote(Favourite remote) async {
    final existing = await (select(favourites)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(favourites).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
