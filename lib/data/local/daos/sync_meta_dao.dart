import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_meta_table.dart';

part 'sync_meta_dao.g.dart';

/// Data access object for [SyncMeta] collection timestamps.
@DriftAccessor(tables: [SyncMeta])
class SyncMetaDao extends DatabaseAccessor<AppDatabase>
    with _$SyncMetaDaoMixin {
  /// Creates a [SyncMetaDao].
  SyncMetaDao(super.db);

  /// Returns the last successful sync timestamp (UTC) for [collection], or `null`.
  Future<DateTime?> getLastSynced(String collection) async {
    final row = await (select(
      syncMeta,
    )..where((t) => t.collection.equals(collection))).getSingleOrNull();
    return row?.lastSyncedAt?.toUtc();
  }

  /// Stores [time] (normalized to UTC) as the latest sync timestamp for [collection].
  Future<void> setLastSynced(String collection, DateTime time) {
    return into(syncMeta).insertOnConflictUpdate(
      SyncMetaCompanion.insert(
        collection: collection,
        lastSyncedAt: Value(time.toUtc()),
      ),
    );
  }
}
