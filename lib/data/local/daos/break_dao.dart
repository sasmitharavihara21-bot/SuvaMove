import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/break_schedules_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

part 'break_dao.g.dart';

/// Data access object for [BreakSchedules].
@DriftAccessor(tables: [BreakSchedules])
class BreakDao extends DatabaseAccessor<AppDatabase> with _$BreakDaoMixin {
  /// Creates a [BreakDao].
  BreakDao(super.db);

  /// Watches all non-deleted break schedules for [userId].
  Stream<List<BreakSchedule>> watchAll(String userId) {
    return (select(breakSchedules)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.startMinuteOfDay)]))
        .watch();
  }

  /// Watches enabled, non-deleted break schedules for [userId].
  Stream<List<BreakSchedule>> watchEnabled(String userId) {
    return (select(breakSchedules)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                t.enabled.equals(true),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.startMinuteOfDay)]))
        .watch();
  }

  /// Returns enabled, non-deleted break schedules for [userId].
  Future<List<BreakSchedule>> getEnabled(String userId) {
    return (select(breakSchedules)
          ..where(
            (t) =>
                t.userId.equals(userId) &
                t.isDeleted.equals(false) &
                t.enabled.equals(true),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.startMinuteOfDay)]))
        .get();
  }

  /// Inserts a new break schedule marked as `pending`.
  Future<int> insertSchedule(BreakSchedulesCompanion schedule) {
    return into(breakSchedules).insert(
      schedule.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing break schedule, bumping `updatedAt` and setting `pending`.
  Future<int> updateSchedule(BreakSchedulesCompanion schedule) async {
    final id = schedule.id.value;
    final existing =
        await (select(breakSchedules)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      schedule.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a break schedule by [id].
  Future<int> softDelete(String id) async {
    final existing =
        await (select(breakSchedules)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      BreakSchedulesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Restores a previously soft-deleted break schedule by [id].
  Future<int> restore(String id) async {
    final existing =
        await (select(breakSchedules)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      BreakSchedulesCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Toggles the [enabled] state of a break schedule by [id].
  Future<int> setEnabled(String id, bool enabled) async {
    final existing =
        await (select(breakSchedules)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      BreakSchedulesCompanion(
        enabled: Value(enabled),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns all unsynced break schedules ordered by `updatedAt` ascending.
  Future<List<BreakSchedule>> getPending() {
    return (select(breakSchedules)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks [id] as `synced`.
  Future<int> markSynced(String id) {
    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      BreakSchedulesCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks [id] as `failed` and increments `syncAttempts`.
  Future<int> markFailed(String id, String error) {
    return (update(breakSchedules)..where((t) => t.id.equals(id))).write(
      BreakSchedulesCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: breakSchedules.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] using last-write-wins.
  Future<bool> upsertFromRemote(BreakSchedule remote) async {
    final existing = await (select(breakSchedules)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(breakSchedules).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
