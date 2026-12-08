import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/routine_items_table.dart';
import 'package:suvamove/data/local/tables/routines_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

part 'routine_dao.g.dart';

/// Data access object for [Routines] and [RoutineItems].
@DriftAccessor(tables: [Routines, RoutineItems])
class RoutineDao extends DatabaseAccessor<AppDatabase> with _$RoutineDaoMixin {
  /// Creates a [RoutineDao].
  RoutineDao(super.db);

  /// Watches all non-deleted routines for [userId], presets first then by name.
  Stream<List<Routine>> watchAll(String userId) {
    return (select(routines)
          ..where((t) => t.userId.equals(userId) & t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.desc(t.isPreset),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();
  }

  /// Searches non-deleted routines by optional [query] and [targetArea].
  Future<List<Routine>> search(
    String userId, {
    String? query,
    String? targetArea,
  }) {
    final trimmed = query?.trim().toLowerCase() ?? '';
    return (select(routines)
          ..where((t) {
            Expression<bool> expr =
                t.userId.equals(userId) & t.isDeleted.equals(false);
            if (targetArea != null && targetArea.isNotEmpty) {
              expr = expr & t.targetArea.equals(targetArea);
            }
            if (trimmed.isNotEmpty) {
              expr = expr &
                  (t.name.lower().like('%$trimmed%') |
                      t.targetArea.lower().like('%$trimmed%'));
            }
            return expr;
          })
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Watches non-deleted items for [routineId] ordered by [position].
  Stream<List<RoutineItem>> watchItemsForRoutine(String routineId) {
    return (select(routineItems)
          ..where(
            (t) => t.routineId.equals(routineId) & t.isDeleted.equals(false),
          )
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .watch();
  }

  /// Inserts a new routine marked as `pending`.
  Future<int> insertRoutine(RoutinesCompanion routine) {
    return into(routines).insert(
      routine.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing routine, bumping `updatedAt` and setting `pending`.
  Future<int> updateRoutine(RoutinesCompanion routine) async {
    final id = routine.id.value;
    final existing =
        await (select(routines)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routines)..where((t) => t.id.equals(id))).write(
      routine.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a routine by [id].
  Future<int> softDeleteRoutine(String id) async {
    final existing =
        await (select(routines)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routines)..where((t) => t.id.equals(id))).write(
      RoutinesCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Inserts a new routine item marked as `pending`.
  Future<int> insertItem(RoutineItemsCompanion item) {
    return into(routineItems).insert(
      item.copyWith(syncStatus: Value(SyncStatus.pending.value)),
    );
  }

  /// Updates an existing routine item, bumping `updatedAt` and setting `pending`.
  Future<int> updateItem(RoutineItemsCompanion item) async {
    final id = item.id.value;
    final existing =
        await (select(routineItems)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routineItems)..where((t) => t.id.equals(id))).write(
      item.copyWith(
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Soft-deletes a routine item by [id].
  Future<int> softDeleteItem(String id) async {
    final existing =
        await (select(routineItems)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routineItems)..where((t) => t.id.equals(id))).write(
      RoutineItemsCompanion(
        isDeleted: const Value(true),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Restores a soft-deleted routine by [id], bumping `updatedAt` and marking `pending`.
  Future<int> restoreRoutine(String id) async {
    final existing =
        await (select(routines)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routines)..where((t) => t.id.equals(id))).write(
      RoutinesCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Restores a soft-deleted routine item by [id].
  Future<int> restoreItem(String id) async {
    final existing =
        await (select(routineItems)..where((t) => t.id.equals(id)))
            .getSingleOrNull();
    final now = DateTime.now().toUtc();
    final bumped = existing != null && !now.isAfter(existing.updatedAt)
        ? existing.updatedAt.add(const Duration(milliseconds: 1))
        : now;

    return (update(routineItems)..where((t) => t.id.equals(id))).write(
      RoutineItemsCompanion(
        isDeleted: const Value(false),
        updatedAt: Value(bumped),
        syncStatus: Value(SyncStatus.pending.value),
      ),
    );
  }

  /// Returns unsynced routines ordered by `updatedAt` ascending.
  Future<List<Routine>> getPendingRoutines() {
    return (select(routines)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks routine [id] as `synced`.
  Future<int> markRoutineSynced(String id) {
    return (update(routines)..where((t) => t.id.equals(id))).write(
      RoutinesCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks routine [id] as `failed` and increments `syncAttempts`.
  Future<int> markRoutineFailed(String id, String error) {
    return (update(routines)..where((t) => t.id.equals(id))).write(
      RoutinesCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: routines.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] routine using last-write-wins.
  Future<bool> upsertRoutineFromRemote(Routine remote) async {
    final existing = await (select(routines)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(routines).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }

  /// Returns unsynced routine items ordered by `updatedAt` ascending.
  Future<List<RoutineItem>> getPendingItems() {
    return (select(routineItems)
          ..where((t) => t.syncStatus.isNotValue(SyncStatus.synced.value))
          ..orderBy([(t) => OrderingTerm.asc(t.updatedAt)]))
        .get();
  }

  /// Marks routine item [id] as `synced`.
  Future<int> markItemSynced(String id) {
    return (update(routineItems)..where((t) => t.id.equals(id))).write(
      RoutineItemsCompanion(
        syncStatus: Value(SyncStatus.synced.value),
        syncAttempts: const Value(0),
        lastError: const Value(null),
      ),
    );
  }

  /// Marks routine item [id] as `failed` and increments `syncAttempts`.
  Future<int> markItemFailed(String id, String error) {
    return (update(routineItems)..where((t) => t.id.equals(id))).write(
      RoutineItemsCompanion.custom(
        syncStatus: Constant(SyncStatus.failed.value),
        syncAttempts: routineItems.syncAttempts + const Constant(1),
        lastError: Constant(error),
      ),
    );
  }

  /// Applies [remote] routine item using last-write-wins.
  Future<bool> upsertItemFromRemote(RoutineItem remote) async {
    final existing = await (select(routineItems)
          ..where((t) => t.id.equals(remote.id)))
        .getSingleOrNull();

    if (existing != null && !remote.updatedAt.isAfter(existing.updatedAt)) {
      return false;
    }

    await into(routineItems).insertOnConflictUpdate(
      remote.copyWith(
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: const Value(null),
      ),
    );
    return true;
  }
}
