import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/routines_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// Completed or in-progress guided mobility session logs.
@TableIndex(name: 'idx_sessions_user_id', columns: {#userId})
@TableIndex(name: 'idx_sessions_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_sessions_sync_status', columns: {#syncStatus})
@TableIndex(name: 'idx_sessions_body_area', columns: {#bodyArea})
@TableIndex(name: 'idx_sessions_started_at', columns: {#startedAt})
class SessionLogs extends Table with SyncColumns {
  /// Optional routine ID executed during this session.
  TextColumn get routineId =>
      text().nullable().references(Routines, #id, onDelete: KeyAction.setNull)();

  /// Target body area for the session.
  TextColumn get bodyArea => text()();

  /// Timestamp when the session began.
  DateTimeColumn get startedAt => dateTime()();

  /// Timestamp when the session finished, or `null` if incomplete.
  DateTimeColumn get completedAt => dateTime().nullable()();

  /// Pain level (0-10) recorded before starting.
  IntColumn get painBefore => integer()();

  /// Pain level (0-10) recorded after completing, if any.
  IntColumn get painAfter => integer().nullable()();

  /// Number of exercises completed.
  IntColumn get exercisesCompleted => integer()();

  /// Total number of exercises in the session.
  IntColumn get exercisesTotal => integer()();

  /// Optional JSON-encoded list of skipped exercise IDs.
  TextColumn get skippedJson => text().nullable()();

  @override
  List<String> get customConstraints => [
        'CHECK (pain_before BETWEEN 0 AND 10)',
        'CHECK (pain_after IS NULL OR pain_after BETWEEN 0 AND 10)',
        'CHECK (exercises_completed >= 0)',
        'CHECK (exercises_total >= 0)',
      ];
}
