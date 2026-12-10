import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// User-logged pain and stiffness check-ins, synced offline-first.
@TableIndex(name: 'idx_pain_user_id', columns: {#userId})
@TableIndex(name: 'idx_pain_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_pain_sync_status', columns: {#syncStatus})
@TableIndex(name: 'idx_pain_body_area', columns: {#bodyArea})
@TableIndex(name: 'idx_pain_logged_at', columns: {#loggedAt})
class PainEntries extends Table with SyncColumns {
  /// Target body area (e.g. `neck`, `lower_back`).
  TextColumn get bodyArea => text()();

  /// Affected side (`left`, `right`, `both`, or `none`).
  TextColumn get side => text()();

  /// Pain intensity on a 0-10 scale.
  IntColumn get painLevel => integer()();

  /// Sensation type (`stiff`, `sharp`, `ache`, `tingling`, or `burning`).
  TextColumn get painType => text()();

  /// Optional user notes (up to 300 characters).
  TextColumn get note => text().nullable()();

  /// Optional JSON array of trigger tag keys (up to 3).
  TextColumn get triggersJson => text().nullable()();

  /// Timestamp when the pain check-in occurred.
  DateTimeColumn get loggedAt => dateTime()();

  @override
  List<String> get customConstraints => [
        'CHECK (pain_level BETWEEN 0 AND 10)',
      ];
}
