import 'package:drift/drift.dart';

/// Tracks the last successful pull timestamp per synced Firestore collection.
class SyncMeta extends Table {
  /// Collection name (primary key).
  TextColumn get collection => text()();

  /// Timestamp of the last completed sync for [collection].
  DateTimeColumn get lastSyncedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {collection};
}
