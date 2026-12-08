import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/pain_entries_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

part 'pain_dao.g.dart';

/// Data access object for [PainEntries].
@DriftAccessor(tables: [PainEntries])
class PainDao extends DatabaseAccessor<AppDatabase> with _$PainDaoMixin {
  /// Creates a [PainDao].
  PainDao(super.db);

  /// Watches all non-deleted pain entries for [userId], newest first.
  Stream<List<PainEntry>> watchAll(String userId) {
    return (select(painEntries)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.loggedAt)]))
        .watch();
  }

  /// Watches non-deleted pain entries filtered by optional date range and [bodyArea].
  Stream<List<PainEntry>> watchByDateRangeAndArea(
    String userId, {
    DateTime? from,
    DateTime? to,
    String? bodyArea,
  }) {
    return _buildFilteredQuery(
      userId,
      from: from,
      to: to,
      bodyArea: bodyArea,
    ).watch();
  }

  /// Fetches non-deleted pain entries filtered by optional date range and [bodyArea].
  Future<List<PainEntry>> getByDateRangeAndArea(
    String userId, {
    DateTime? from,
    DateTime? to,
    String? bodyArea,
  }) {
    return _buildFilteredQuery(
      userId,
      from: from,
      to: to,
      bodyArea: bodyArea,
    ).get();
  }

  SimpleSelectStatement<$PainEntriesTable, PainEntry> _buildFilteredQuery(
    String userId, {
    DateTime? from,
    DateTime? to,
    String? bodyArea,
  }) {
    return select(painEntries)
      ..where((t) {
        Expression<bool> expr =
            t.userId.equals(userId) & t.isDeleted.equals(false);
        if (from != null) {
          expr = expr & t.loggedAt.isBiggerOrEqualValue(from);
        }
        if (to != null) {
          expr = expr & t.loggedAt.isSmallerOrEqualValue(to);
        }
        if (bodyArea != null && bodyArea.isNotEmpty) {
          expr = expr & t.bodyArea.equals(bodyArea);
        }
        return expr;
      })
      ..orderBy([(t) => OrderingTerm.desc(t.loggedAt)]);
  }

  /// Returns the most recent non-deleted pain entry per body area for [userId].
  Future<Map<String, PainEntry>> getLatestPerArea(String userId) async {
    final rows = await (select(painEntries)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.loggedAt)]))
        .get();

    final latest = <String, PainEntry>{};
    for (final row in rows) {
      latest.putIfAbsent(row.bodyArea, () => row);
    }
    return latest;
  }

  /// Inserts a new pain entry marked as `pending`.
  Future<int> insertEntry(PainEntriesCompanion entry) {
    return into(painEntries).insert(
      entry.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing pain entry, bumping `updatedAt` and setting `pending`.
  Future<int> updateEntry(PainEntriesCompanion entry) async {
    final id = entry.id.value;
    final existing =
        await (select(painEntries)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(painEntries)..where((t) => t.id.equals(id))).write(
      entry.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a pain entry by [id], bumping `updatedAt` and marking `pending`.
  Future<int> softDelete(String id) async {
    final existing =
        await (select(painEntries)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(painEntries)..where((t) => t.id.equals(id))).write(
      PainEntriesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Restores a soft-deleted pain entry by [id], bumping `updatedAt` and marking `pending`.
  Future<int> restore(String id) async {
    final existing =
        await (select(painEntries)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(painEntries)..where((t) => t.id.equals(id))).write(
      PainEntriesCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns all entries not yet synced, ordered oldest `updatedAt` first.
  Future<List<PainEntry>> getPending() {
    return (select(painEntries)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks [id] as `synced` and clears error state.
  Future<int> markSynced(String id) {
    return (update(painEntries)..where((t) => t.id.equals(id))).write(
      PainEntriesCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks [id] as `failed` and increments `syncAttempts`.
  Future<int> markFailed(String id, String error) {
    return (update(painEntries)..where((t) => t.id.equals(id))).write(
      PainEntriesCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: painEntries.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] using last-write-wins, preserving newer or pending local rows.
  Future<bool> upsertFromRemote(PainEntry remote) async {
    final existing = await (select(painEntries)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(painEntries).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
