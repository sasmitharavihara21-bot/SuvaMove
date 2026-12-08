import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/favourite_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

/// Offline-first repository for user-bookmarked exercises and routines.
class FavouriteRepository {
  /// Creates a [FavouriteRepository].
  FavouriteRepository({
    required this.favouriteDao,
    required this.getCurrentUserId,
    required this.uuid,
    required this.clock,
    required this.syncRequester,
  });

  /// Local Drift DAO.
  final FavouriteDao favouriteDao;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// UUID v4 generator.
  final Uuid uuid;

  /// UTC clock provider.
  final DateTime Function() clock;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches non-deleted favourites for [targetType] (`exercise` or `routine`).
  Stream<List<Favourite>> watchByType(String targetType) {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return favouriteDao.watchByType(uid, targetType);
  }

  /// Watches all non-deleted favourites for the current user.
  Stream<List<Favourite>> watchAll() {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return favouriteDao.watchAll(uid);
  }

  /// Toggles a favourite: creates it if absent, or soft-deletes it if present.
  /// Returns `true` if now favourited, `false` if removed.
  Future<Result<bool>> toggle({
    required String targetId,
    required String targetType,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    if (targetId.trim().isEmpty ||
        (targetType != 'exercise' && targetType != 'routine')) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {'target': 'Invalid favourite target.'},
        ),
      );
    }

    try {
      final existing = await (favouriteDao.select(favouriteDao.favourites)
            ..where(
              (t) =>
                  t.userId.equals(uid) &
                  t.targetId.equals(targetId) &
                  t.targetType.equals(targetType) &
                  t.isDeleted.equals(false),
            ))
          .getSingleOrNull();

      if (existing != null) {
        await favouriteDao.softDelete(existing.id);
        syncRequester.requestSync();
        return const Success(false);
      }

      final now = clock().toUtc();
      await favouriteDao.insertFavourite(
        FavouritesCompanion.insert(
          id: uuid.v4(),
          userId: uid,
          createdAt: now,
          updatedAt: now,
          syncStatus: Value(SyncStatus.pending.value),
          targetId: targetId,
          targetType: targetType,
        ),
      );
      syncRequester.requestSync();
      return const Success(true);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }
}
