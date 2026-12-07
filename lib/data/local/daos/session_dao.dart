import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/session_logs_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

part 'session_dao.g.dart';

/// Data access object for [SessionLogs].
@DriftAccessor(tables: [SessionLogs])
class SessionDao extends DatabaseAccessor<AppDatabase> with _$SessionDaoMixin {
  /// Creates a [SessionDao].
  SessionDao(super.db);

  /// Watches all non-deleted session logs for [userId], newest first.
  Stream<List<SessionLog>> watchAll(String userId) {
    return (select(sessionLogs)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .watch();
  }

  /// Returns non-deleted session logs within an optional date range.
  Future<List<SessionLog>> getByDateRange(
    String userId, {
    DateTime? from,
    DateTime? to,
  }) {
    return (select(sessionLogs)
          ..where((t) {
            Expression<bool> expr =
                t.userId.equals(userId) & t.isDeleted.equals(false);
            if (from != null) {
              expr = expr & t.startedAt.isBiggerOrEqualValue(from);
            }
            if (to != null) {
              expr = expr & t.startedAt.isSmallerOrEqualValue(to);
            }
            return expr;
          })
          ..orderBy([(t) => OrderingTerm.desc(t.startedAt)]))
        .get();
  }

  /// Inserts a new session log marked as `pending`.
  Future<int> insertSession(SessionLogsCompanion session) {
    return into(sessionLogs).insert(
      session.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing session log, bumping `updatedAt` and setting `pending`.
  Future<int> updateSession(SessionLogsCompanion session) async {
    final id = session.id.value;
    final existing =
        await (select(sessionLogs)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(sessionLogs)..where((t) => t.id.equals(id))).write(
      session.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a session log by [id].
  Future<int> softDelete(String id) async {
    final existing =
        await (select(sessionLogs)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(sessionLogs)..where((t) => t.id.equals(id))).write(
      SessionLogsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns all unsynced session logs ordered by `updatedAt` ascending.
  Future<List<SessionLog>> getPending() {
    return (select(sessionLogs)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks [id] as `synced`.
  Future<int> markSynced(String id) {
    return (update(sessionLogs)..where((t) => t.id.equals(id))).write(
      SessionLogsCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks [id] as `failed` and increments `syncAttempts`.
  Future<int> markFailed(String id, String error) {
    return (update(sessionLogs)..where((t) => t.id.equals(id))).write(
      SessionLogsCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: sessionLogs.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] using last-write-wins.
  Future<bool> upsertFromRemote(SessionLog remote) async {
    final existing = await (select(sessionLogs)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(sessionLogs).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
