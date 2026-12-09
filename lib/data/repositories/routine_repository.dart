import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

/// Input model for creating or updating a routine step.
class RoutineItemInput {
  /// Creates a [RoutineItemInput].
  const RoutineItemInput({
    required this.exerciseId,
    required this.durationSeconds,
  });

  /// Exercise identifier.
  final String exerciseId;

  /// Step duration in seconds (5-600).
  final int durationSeconds;
}

/// Routine item paired with its resolved exercise details.
class RoutineItemWithExercise {
  /// Creates a [RoutineItemWithExercise].
  const RoutineItemWithExercise({
    required this.item,
    required this.exercise,
  });

  /// The routine item row.
  final RoutineItem item;

  /// Associated exercise row, if present.
  final ExercisesTableData? exercise;
}

/// Full routine details including ordered items and total duration.
class RoutineDetail {
  /// Creates a [RoutineDetail].
  const RoutineDetail({
    required this.routine,
    required this.items,
  });

  /// The routine row.
  final Routine routine;

  /// Ordered items with exercise metadata.
  final List<RoutineItemWithExercise> items;

  /// Total duration in seconds.
  int get totalDurationSeconds =>
      items.fold(0, (sum, entry) => sum + entry.item.durationSeconds);
}

/// Routine row paired with computed exercise count, total duration, and
/// first exercise illustration key for library cards.
class RoutineSummary {
  /// Creates a [RoutineSummary].
  const RoutineSummary({
    required this.routine,
    required this.exerciseCount,
    required this.totalDurationSeconds,
    this.firstIllustrationKey,
  });

  /// The routine row.
  final Routine routine;

  /// Number of non-deleted steps in this routine.
  final int exerciseCount;

  /// Sum of step durations in seconds.
  final int totalDurationSeconds;

  /// Illustration key of the first exercise, if any.
  final String? firstIllustrationKey;
}

/// Offline-first repository for preset and user-created routines.
class RoutineRepository {
  /// Creates a [RoutineRepository].
  RoutineRepository({
    required this.db,
    required this.getCurrentUserId,
    required this.uuid,
    required this.clock,
    required this.syncRequester,
  });

  /// Drift database for atomic multi-table transactions.
  final AppDatabase db;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// UUID v4 generator.
  final Uuid uuid;

  /// UTC clock provider.
  final DateTime Function() clock;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches combined preset and user routines with optional filters.
  Stream<List<Routine>> watchAll({
    String? query,
    String? targetArea,
    int? maxDurationSeconds,
  }) {
    final uid = _uid();
    final q = query?.trim().toLowerCase() ?? '';

    final routinesStream = (db.select(db.routines)
          ..where((t) {
            Expression<bool> expr = t.isDeleted.equals(false);
            if (uid != null) {
              expr = expr &
                  (t.userId.equals(uid) |
                      t.userId.equals(SeedService.presetUserId));
            } else {
              expr = expr & t.userId.equals(SeedService.presetUserId);
            }
            if (targetArea != null && targetArea.isNotEmpty) {
              expr = expr & t.targetArea.equals(targetArea);
            }
            if (q.isNotEmpty) {
              expr = expr &
                  (t.name.lower().like('%$q%') |
                      t.targetArea.lower().like('%$q%'));
            }
            return expr;
          })
          ..orderBy([
            (t) => OrderingTerm.desc(t.isPreset),
            (t) => OrderingTerm.asc(t.name),
          ]))
        .watch();

    if (maxDurationSeconds == null) {
      return routinesStream;
    }

    return routinesStream.asyncMap((routines) async {
      final filtered = <Routine>[];
      for (final r in routines) {
        final items = await db.routineDao.watchItemsForRoutine(r.id).first;
        final total = items.fold<int>(0, (s, i) => s + i.durationSeconds);
        if (total <= maxDurationSeconds) {
          filtered.add(r);
        }
      }
      return filtered;
    });
  }

  /// Watches combined preset and user routines with computed duration,
  /// exercise count, and first exercise illustration key.
  Stream<List<RoutineSummary>> watchAllWithStats() {
    return watchAll().asyncMap((routines) async {
      final summaries = <RoutineSummary>[];
      for (final r in routines) {
        final items = await db.routineDao.watchItemsForRoutine(r.id).first;
        final total = items.fold<int>(0, (s, i) => s + i.durationSeconds);
        String? firstKey;
        if (items.isNotEmpty) {
          final firstEx = await db.exerciseDao.getById(items.first.exerciseId);
          firstKey = firstEx?.illustrationKey ?? items.first.exerciseId;
        }
        summaries.add(
          RoutineSummary(
            routine: r,
            exerciseCount: items.length,
            totalDurationSeconds: total,
            firstIllustrationKey: firstKey,
          ),
        );
      }
      return summaries;
    });
  }

  /// Watches a single routine with its ordered items and exercise details,
  /// scoped to presets and the currently signed-in user.
  Stream<RoutineDetail?> watchById(String routineId) {
    final uid = _uid();
    final routineQuery = db.select(db.routines)
      ..where((t) {
        final ownerScope = uid != null
            ? (t.userId.equals(uid) |
                t.userId.equals(SeedService.presetUserId))
            : t.userId.equals(SeedService.presetUserId);
        return t.id.equals(routineId) & t.isDeleted.equals(false) & ownerScope;
      });

    return routineQuery.watchSingleOrNull().asyncMap((routine) async {
      if (routine == null) return null;
      final items = await db.routineDao.watchItemsForRoutine(routine.id).first;
      final detailed = <RoutineItemWithExercise>[];
      for (final item in items) {
        final ex = await db.exerciseDao.getById(item.exerciseId);
        detailed.add(RoutineItemWithExercise(item: item, exercise: ex));
      }
      return RoutineDetail(routine: routine, items: detailed);
    });
  }

  /// Creates a user routine and its items in one atomic transaction.
  Future<Result<String>> create({
    required String name,
    required String targetArea,
    required String level,
    String? description,
    required List<RoutineItemInput> items,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final validation = await _validateRoutine(
      uid: uid,
      name: name,
      targetArea: targetArea,
      level: level,
      items: items,
    );
    if (validation != null) return Failure(validation);

    try {
      final now = clock().toUtc();
      final routineId = uuid.v4();
      final trimmedName = name.trim();
      final trimmedDesc = description?.trim();

      await db.transaction(() async {
        await db.routineDao.insertRoutine(
          RoutinesCompanion.insert(
            id: routineId,
            userId: uid,
            createdAt: now,
            updatedAt: now,
            syncStatus: Value(SyncStatus.pending.value),
            name: trimmedName,
            targetArea: targetArea.trim(),
            level: level.trim(),
            isPreset: const Value(false),
            description: Value(
              (trimmedDesc == null || trimmedDesc.isEmpty) ? null : trimmedDesc,
            ),
          ),
        );

        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          await db.routineDao.insertItem(
            RoutineItemsCompanion.insert(
              id: uuid.v4(),
              userId: uid,
              createdAt: now,
              updatedAt: now,
              syncStatus: Value(SyncStatus.pending.value),
              routineId: routineId,
              exerciseId: item.exerciseId,
              position: i,
              durationSeconds: item.durationSeconds,
            ),
          );
        }
      });

      syncRequester.requestSync();
      return Success(routineId);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates a user routine and replaces its items in one atomic transaction.
  Future<Result<void>> update({
    required String id,
    required String name,
    required String targetArea,
    required String level,
    String? description,
    required List<RoutineItemInput> items,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final existing = await (db.select(db.routines)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) {
      return const Failure(NotFoundFailure());
    }
    if (existing.isPreset) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {'routine': 'Preset routines cannot be edited.'},
          message: 'Preset routines cannot be edited.',
        ),
      );
    }

    final validation = await _validateRoutine(
      uid: uid,
      name: name,
      targetArea: targetArea,
      level: level,
      items: items,
      excludeRoutineId: id,
    );
    if (validation != null) return Failure(validation);

    try {
      final now = clock().toUtc();
      final trimmedDesc = description?.trim();

      await db.transaction(() async {
        await db.routineDao.updateRoutine(
          RoutinesCompanion(
            id: Value(id),
            name: Value(name.trim()),
            targetArea: Value(targetArea.trim()),
            level: Value(level.trim()),
            description: Value(
              (trimmedDesc == null || trimmedDesc.isEmpty) ? null : trimmedDesc,
            ),
          ),
        );

        final oldItems = await db.routineDao.watchItemsForRoutine(id).first;
        for (final oldItem in oldItems) {
          await db.routineDao.softDeleteItem(oldItem.id);
        }

        for (var i = 0; i < items.length; i++) {
          final item = items[i];
          await db.routineDao.insertItem(
            RoutineItemsCompanion.insert(
              id: uuid.v4(),
              userId: uid,
              createdAt: now,
              updatedAt: now,
              syncStatus: Value(SyncStatus.pending.value),
              routineId: id,
              exerciseId: item.exerciseId,
              position: i,
              durationSeconds: item.durationSeconds,
            ),
          );
        }
      });

      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Soft-deletes a user routine and its items in one transaction.
  Future<Result<void>> softDelete(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());

    final existing = await (db.select(db.routines)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) return const Failure(NotFoundFailure());
    if (existing.isPreset) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {'routine': 'Preset routines cannot be deleted.'},
          message: 'Preset routines cannot be deleted.',
        ),
      );
    }

    try {
      await db.transaction(() async {
        final items = await db.routineDao.watchItemsForRoutine(id).first;
        for (final item in items) {
          await db.routineDao.softDeleteItem(item.id);
        }
        await db.routineDao.softDeleteRoutine(id);
      });
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Restores a soft-deleted user routine and its items in one transaction.
  Future<Result<void>> restore(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());

    final existing = await (db.select(db.routines)
          ..where((t) => t.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return const Failure(NotFoundFailure());
    if (existing.isPreset) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {'routine': 'Preset routines cannot be modified.'},
          message: 'Preset routines cannot be modified.',
        ),
      );
    }

    try {
      await db.transaction(() async {
        await db.routineDao.restoreRoutine(id);
        final items = await (db.select(db.routineItems)
              ..where((t) => t.routineId.equals(id) & t.isDeleted.equals(true)))
            .get();
        for (final item in items) {
          await db.routineDao.restoreItem(item.id);
        }
      });
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Reorders routine items according to [orderedItemIds].
  Future<Result<void>> reorderItems({
    required String routineId,
    required List<String> orderedItemIds,
  }) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());

    final existing = await (db.select(db.routines)
          ..where((t) => t.id.equals(routineId) & t.isDeleted.equals(false)))
        .getSingleOrNull();
    if (existing == null) return const Failure(NotFoundFailure());
    if (existing.isPreset) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {'routine': 'Preset routines cannot be modified.'},
          message: 'Preset routines cannot be modified.',
        ),
      );
    }

    try {
      await db.transaction(() async {
        for (var pos = 0; pos < orderedItemIds.length; pos++) {
          await db.routineDao.updateItem(
            RoutineItemsCompanion(
              id: Value(orderedItemIds[pos]),
              position: Value(pos),
            ),
          );
        }
      });
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Duplicates a preset routine into a new user-owned routine (`isPreset=false`).
  Future<Result<String>> duplicatePreset(String presetRoutineId) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final preset = await (db.select(db.routines)
          ..where(
            (t) => t.id.equals(presetRoutineId) & t.isDeleted.equals(false),
          ))
        .getSingleOrNull();
    if (preset == null) return const Failure(NotFoundFailure());

    final items = await db.routineDao.watchItemsForRoutine(preset.id).first;
    final copyName = await _uniqueCopyName(uid, preset.name);

    return create(
      name: copyName,
      targetArea: preset.targetArea,
      level: preset.level,
      description: preset.description,
      items: items
          .map(
            (i) => RoutineItemInput(
              exerciseId: i.exerciseId,
              durationSeconds: i.durationSeconds,
            ),
          )
          .toList(),
    );
  }

  Future<String> _uniqueCopyName(String uid, String baseName) async {
    final userRoutines = await (db.select(db.routines)
          ..where(
            (t) =>
                t.userId.equals(uid) &
                t.isPreset.equals(false) &
                t.isDeleted.equals(false),
          ))
        .get();
    final existingNames =
        userRoutines.map((r) => r.name.trim().toLowerCase()).toSet();

    var candidate = '$baseName (Copy)';
    if (candidate.length > 40) {
      candidate = candidate.substring(0, 40).trim();
    }
    var index = 2;
    while (existingNames.contains(candidate.toLowerCase())) {
      final suffix = ' ($index)';
      final maxBase = 40 - suffix.length;
      final prefix =
          baseName.length > maxBase ? baseName.substring(0, maxBase) : baseName;
      candidate = '$prefix$suffix';
      index++;
    }
    return candidate;
  }

  Future<ValidationFailure?> _validateRoutine({
    required String uid,
    required String name,
    required String targetArea,
    required String level,
    required List<RoutineItemInput> items,
    String? excludeRoutineId,
  }) async {
    final errors = <String, String>{};
    final nameErr = Validators.routineName(name);
    if (nameErr != null) {
      errors['name'] = nameErr;
    } else {
      final normalized = name.trim().toLowerCase();
      final userRoutines = await (db.select(db.routines)
            ..where(
              (t) =>
                  t.userId.equals(uid) &
                  t.isPreset.equals(false) &
                  t.isDeleted.equals(false),
            ))
          .get();
      final duplicate = userRoutines.any(
        (r) =>
            r.id != excludeRoutineId &&
            r.name.trim().toLowerCase() == normalized,
      );
      if (duplicate) {
        errors['name'] = 'You already have a routine with this name.';
      }
    }

    final areaErr =
        Validators.requiredField(targetArea, fieldName: 'Target area');
    if (areaErr != null) errors['targetArea'] = areaErr;

    final levelErr = Validators.requiredField(level, fieldName: 'Level');
    if (levelErr != null) errors['level'] = levelErr;

    if (items.isEmpty) {
      errors['items'] = 'Add at least one exercise to the routine.';
    } else {
      for (var i = 0; i < items.length; i++) {
        final durErr = Validators.exerciseDuration(items[i].durationSeconds);
        if (durErr != null) {
          errors['items'] = durErr;
          break;
        }
      }
    }

    if (errors.isEmpty) return null;
    return ValidationFailure(fieldErrors: errors);
  }
}
