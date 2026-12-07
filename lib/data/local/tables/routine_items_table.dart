import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/exercises_table.dart';
import 'package:suvamove/data/local/tables/routines_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// Ordered exercise steps belonging to a [Routines] record.
@TableIndex(name: 'idx_routine_items_user_id', columns: {#userId})
@TableIndex(name: 'idx_routine_items_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_routine_items_sync_status', columns: {#syncStatus})
@TableIndex(name: 'idx_routine_items_routine_id', columns: {#routineId})
class RoutineItems extends Table with SyncColumns {
  /// Parent routine ID.
  TextColumn get routineId =>
      text().references(Routines, #id, onDelete: KeyAction.cascade)();

  /// Referenced exercise ID.
  TextColumn get exerciseId =>
      text().references(ExercisesTable, #id, onDelete: KeyAction.restrict)();

  /// Zero-based display order within the routine.
  IntColumn get position => integer()();

  /// Duration for this step in seconds.
  IntColumn get durationSeconds => integer()();

  @override
  List<String> get customConstraints => [
        'CHECK (position >= 0)',
        'CHECK (duration_seconds > 0)',
      ];
}
