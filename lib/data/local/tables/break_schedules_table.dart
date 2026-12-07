import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/routines_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// User-configured movement break reminder schedules.
@TableIndex(name: 'idx_breaks_user_id', columns: {#userId})
@TableIndex(name: 'idx_breaks_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_breaks_sync_status', columns: {#syncStatus})
class BreakSchedules extends Table with SyncColumns {
  /// User-facing label for the schedule (e.g. `Workday Stretch`).
  TextColumn get label => text()();

  /// Reminder interval in minutes (15-240).
  IntColumn get intervalMinutes => integer()();

  /// Active window start as minute of day (0-1439).
  IntColumn get startMinuteOfDay => integer()();

  /// Active window end as minute of day (0-1439).
  IntColumn get endMinuteOfDay => integer()();

  /// Bitmask of active weekdays (Mon-Sun).
  IntColumn get daysMask => integer()();

  /// Optional linked routine ID to launch from the reminder.
  TextColumn get routineId =>
      text().nullable().references(Routines, #id, onDelete: KeyAction.setNull)();

  /// Whether this break schedule is currently active.
  BoolColumn get enabled => boolean().withDefault(const Constant(true))();

  @override
  List<String> get customConstraints => [
        'CHECK (interval_minutes > 0)',
        'CHECK (start_minute_of_day BETWEEN 0 AND 1439)',
        'CHECK (end_minute_of_day BETWEEN 0 AND 1439)',
        'CHECK (end_minute_of_day > start_minute_of_day)',
      ];
}
