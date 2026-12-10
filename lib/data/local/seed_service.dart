import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

/// Summary of records processed during a [SeedService.seed] run.
class SeedSummary {
  /// Creates a [SeedSummary].
  const SeedSummary({
    required this.insertedExercises,
    required this.updatedExercises,
    required this.skippedExercises,
    required this.insertedRoutines,
    required this.updatedRoutines,
    required this.insertedRoutineItems,
    required this.updatedRoutineItems,
  });

  /// Number of newly inserted exercises.
  final int insertedExercises;

  /// Number of exercises updated due to a higher content version.
  final int updatedExercises;

  /// Number of exercises left untouched at the current or newer version.
  final int skippedExercises;

  /// Number of newly inserted preset routines.
  final int insertedRoutines;

  /// Number of existing preset routines refreshed by ID.
  final int updatedRoutines;

  /// Number of newly inserted preset routine items.
  final int insertedRoutineItems;

  /// Number of existing preset routine items refreshed by ID.
  final int updatedRoutineItems;

  @override
  String toString() =>
      'SeedSummary(exercises: +$insertedExercises/~$updatedExercises/=$skippedExercises, '
      'routines: +$insertedRoutines/~$updatedRoutines, '
      'items: +$insertedRoutineItems/~$updatedRoutineItems)';
}

/// Idempotently seeds static exercises and preset routines from JSON assets.
class SeedService {
  /// Creates a [SeedService] writing to [db].
  SeedService(
    this._db, {
    AssetBundle? bundle,
    this.contentVersion = currentContentVersion,
  }) : _bundle = bundle ?? rootBundle;

  /// Current bundled seed content version.
  static const int currentContentVersion = 2;

  /// Fixed `userId` assigned to built-in preset routines and items.
  static const String presetUserId = 'preset';

  static const String _exercisesAssetPath = 'assets/data/exercises.json';
  static const String _routinesAssetPath = 'assets/data/routines.json';

  final AppDatabase _db;
  final AssetBundle _bundle;

  /// Target content version for this seed run.
  final int contentVersion;

  /// Loads `exercises.json` and `routines.json` and seeds them idempotently.
  Future<Result<SeedSummary>> seed() async {
    try {
      final exercisesRaw = await _bundle.loadString(_exercisesAssetPath);
      final routinesRaw = await _bundle.loadString(_routinesAssetPath);

      final exercisesJson =
          (jsonDecode(exercisesRaw) as List<dynamic>).cast<Map<String, dynamic>>();
      final routinesJson =
          (jsonDecode(routinesRaw) as List<dynamic>).cast<Map<String, dynamic>>();

      final exerciseIds = <String>{
        for (final item in exercisesJson) item['id'] as String,
      };

      // Validate referential integrity before mutating the database.
      for (final routine in routinesJson) {
        final routineId = routine['id'] as String;
        final items =
            (routine['items'] as List<dynamic>).cast<Map<String, dynamic>>();
        for (final item in items) {
          final exerciseId = item['exerciseId'] as String;
          if (!exerciseIds.contains(exerciseId)) {
            final message =
                'Preset routine "$routineId" references unknown exerciseId "$exerciseId".';
            if (kDebugMode) {
              throw StateError(message);
            }
            return Failure(
              ValidationFailure(
                fieldErrors: {'exerciseId': message},
                message: message,
              ),
            );
          }
        }
      }

      var insertedExercises = 0;
      var updatedExercises = 0;
      var skippedExercises = 0;
      var insertedRoutines = 0;
      var updatedRoutines = 0;
      var insertedRoutineItems = 0;
      var updatedRoutineItems = 0;

      final now = DateTime.now().toUtc();

      await _db.transaction(() async {
        for (final raw in exercisesJson) {
          final id = raw['id'] as String;
          final existing = await _db.exerciseDao.getById(id);
          final companion = _exerciseCompanion(raw, contentVersion);

          if (existing == null) {
            await _db.into(_db.exercisesTable).insert(companion);
            insertedExercises++;
          } else if (contentVersion > existing.contentVersion) {
            await _db
                .into(_db.exercisesTable)
                .insertOnConflictUpdate(companion);
            updatedExercises++;
          } else {
            skippedExercises++;
          }
        }

        for (final raw in routinesJson) {
          final routineId = raw['id'] as String;
          final existingRoutine = await (_db.select(_db.routines)
                ..where((t) => t.id.equals(routineId)))
              .getSingleOrNull();

          if (existingRoutine == null) {
            await _db.into(_db.routines).insert(
                  RoutinesCompanion.insert(
                    id: routineId,
                    userId: presetUserId,
                    createdAt: now,
                    updatedAt: now,
                    isDeleted: const Value(false),
                    syncStatus: Value(SyncStatus.synced.value),
                    syncAttempts: const Value(0),
                    name: raw['name'] as String,
                    targetArea: raw['targetArea'] as String,
                    level: raw['level'] as String,
                    isPreset: const Value(true),
                    description: Value(raw['description'] as String?),
                  ),
                );
            insertedRoutines++;
          } else {
            await (_db.update(_db.routines)
                  ..where((t) => t.id.equals(routineId)))
                .write(
              RoutinesCompanion(
                updatedAt: Value(now),
                isDeleted: const Value(false),
                syncStatus: Value(SyncStatus.synced.value),
                syncAttempts: const Value(0),
                name: Value(raw['name'] as String),
                targetArea: Value(raw['targetArea'] as String),
                level: Value(raw['level'] as String),
                isPreset: const Value(true),
                description: Value(raw['description'] as String?),
              ),
            );
            updatedRoutines++;
          }

          final items =
              (raw['items'] as List<dynamic>).cast<Map<String, dynamic>>();
          for (var position = 0; position < items.length; position++) {
            final item = items[position];
            final itemId = '${routineId}_item_$position';
            final existingItem = await (_db.select(_db.routineItems)
                  ..where((t) => t.id.equals(itemId)))
                .getSingleOrNull();

            if (existingItem == null) {
              await _db.into(_db.routineItems).insert(
                    RoutineItemsCompanion.insert(
                      id: itemId,
                      userId: presetUserId,
                      createdAt: now,
                      updatedAt: now,
                      isDeleted: const Value(false),
                      syncStatus: Value(SyncStatus.synced.value),
                      syncAttempts: const Value(0),
                      routineId: routineId,
                      exerciseId: item['exerciseId'] as String,
                      position: position,
                      durationSeconds: item['durationSeconds'] as int,
                    ),
                  );
              insertedRoutineItems++;
            } else {
              await (_db.update(_db.routineItems)
                    ..where((t) => t.id.equals(itemId)))
                  .write(
                RoutineItemsCompanion(
                  updatedAt: Value(now),
                  isDeleted: const Value(false),
                  syncStatus: Value(SyncStatus.synced.value),
                  syncAttempts: const Value(0),
                  exerciseId: Value(item['exerciseId'] as String),
                  position: Value(position),
                  durationSeconds: Value(item['durationSeconds'] as int),
                ),
              );
              updatedRoutineItems++;
            }
          }
        }
      });

      return Success(
        SeedSummary(
          insertedExercises: insertedExercises,
          updatedExercises: updatedExercises,
          skippedExercises: skippedExercises,
          insertedRoutines: insertedRoutines,
          updatedRoutines: updatedRoutines,
          insertedRoutineItems: insertedRoutineItems,
          updatedRoutineItems: updatedRoutineItems,
        ),
      );
    } on StateError {
      rethrow;
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  ExercisesTableCompanion _exerciseCompanion(
    Map<String, dynamic> raw,
    int version,
  ) {
    final rawInstructions = raw['instructions'];
    final instructions = rawInstructions is List
        ? rawInstructions.map((e) => e.toString()).join('\n')
        : rawInstructions.toString();

    return ExercisesTableCompanion.insert(
      id: raw['id'] as String,
      name: raw['name'] as String,
      bodyArea: raw['bodyArea'] as String,
      instructions: instructions,
      durationSeconds: raw['durationSeconds'] as int,
      difficulty: raw['difficulty'] as String,
      illustrationKey: raw['illustrationKey'] as String,
      safetyNote: raw['safetyNote'] as String,
      contentVersion: version,
      sidesMode: Value((raw['sidesMode'] as String?) ?? 'both'),
    );
  }
}
