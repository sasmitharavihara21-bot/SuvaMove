import 'package:drift/drift.dart';

/// Synchronization state of a locally stored record.
enum SyncStatus {
  /// Created or modified locally and waiting to be pushed to Firestore.
  pending,

  /// Successfully synchronized with Firestore.
  synced,

  /// Last synchronization attempt failed and will be retried.
  failed;

  /// Storage string representation used in SQLite and Firestore.
  String get value => name;

  /// Parses a stored string into a [SyncStatus], defaulting to [pending].
  static SyncStatus fromValue(String? raw) {
    for (final status in SyncStatus.values) {
      if (status.name == raw) {
        return status;
      }
    }
    return SyncStatus.pending;
  }
}

/// Standard synchronization metadata columns shared by all synced tables.
mixin SyncMetadataColumns on Table {
  /// Firebase Auth UID of the owning user.
  TextColumn get userId => text()();

  /// Timestamp when the record was first created on device.
  DateTimeColumn get createdAt => dateTime()();

  /// Timestamp of the latest local or remote modification.
  DateTimeColumn get updatedAt => dateTime()();

  /// Soft-delete flag so deletions can propagate during sync.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Current synchronization state (`pending`, `synced`, or `failed`).
  TextColumn get syncStatus =>
      text().withDefault(Constant(SyncStatus.pending.value))();

  /// Number of consecutive failed sync attempts.
  IntColumn get syncAttempts => integer().withDefault(const Constant(0))();

  /// Last sync error message, if any.
  TextColumn get lastError => text().nullable()();
}

/// Standard primary key (`id`) plus synchronization metadata columns.
mixin SyncColumns on Table implements SyncMetadataColumns {
  /// Device-generated UUID v4 primary key.
  TextColumn get id => text()();

  @override
  TextColumn get userId => text()();

  @override
  DateTimeColumn get createdAt => dateTime()();

  @override
  DateTimeColumn get updatedAt => dateTime()();

  @override
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  @override
  TextColumn get syncStatus =>
      text().withDefault(Constant(SyncStatus.pending.value))();

  @override
  IntColumn get syncAttempts => integer().withDefault(const Constant(0))();

  @override
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
