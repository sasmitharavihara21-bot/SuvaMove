import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// User-bookmarked exercises or routines.
@TableIndex(name: 'idx_favourites_user_id', columns: {#userId})
@TableIndex(name: 'idx_favourites_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_favourites_sync_status', columns: {#syncStatus})
class Favourites extends Table with SyncColumns {
  /// Identifier of the favourited exercise or routine.
  TextColumn get targetId => text()();

  /// Kind of target (`exercise` or `routine`).
  TextColumn get targetType => text()();
}
