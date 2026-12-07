import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// Preset and user-created mobility routines.
@TableIndex(name: 'idx_routines_user_id', columns: {#userId})
@TableIndex(name: 'idx_routines_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_routines_sync_status', columns: {#syncStatus})
@TableIndex(name: 'idx_routines_target_area', columns: {#targetArea})
class Routines extends Table with SyncColumns {
  /// Routine display name.
  TextColumn get name => text()();

  /// Primary body area addressed by the routine.
  TextColumn get targetArea => text()();

  /// Difficulty level (`beginner`, `gentle`, or `moderate`).
  TextColumn get level => text()();

  /// Whether this is a built-in preset routine.
  BoolColumn get isPreset => boolean().withDefault(const Constant(false))();

  /// Optional routine description.
  TextColumn get description => text().nullable()();
}
