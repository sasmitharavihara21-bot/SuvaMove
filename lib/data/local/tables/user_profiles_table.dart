import 'package:drift/drift.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// User profile and preferences keyed by Firebase Auth [uid].
@TableIndex(name: 'idx_profiles_user_id', columns: {#userId})
@TableIndex(name: 'idx_profiles_updated_at', columns: {#updatedAt})
@TableIndex(name: 'idx_profiles_sync_status', columns: {#syncStatus})
class UserProfiles extends Table with SyncMetadataColumns {
  /// Firebase Auth UID used as the primary key.
  TextColumn get uid => text()();

  /// User's display name.
  TextColumn get displayName => text()();

  /// Primary daily work style (e.g. `desk`, `standing`, `mixed`).
  TextColumn get workType => text()();

  /// JSON-encoded list of focus pain areas.
  TextColumn get painAreasJson => text()();

  /// Theme preference (`system`, `light`, or `dark`).
  TextColumn get darkModePref =>
      text().withDefault(const Constant('system'))();

  /// Whether break reminders are enabled globally.
  BoolColumn get remindersEnabled =>
      boolean().withDefault(const Constant(true))();

  /// Timestamp when the user accepted the health safety disclaimer.
  DateTimeColumn get disclaimerAcceptedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {uid};
}
