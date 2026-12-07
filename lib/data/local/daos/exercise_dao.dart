import 'package:drift/drift.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/exercises_table.dart';

part 'exercise_dao.g.dart';

/// Data access object for static seeded [ExercisesTable] records.
@DriftAccessor(tables: [ExercisesTable])
class ExerciseDao extends DatabaseAccessor<AppDatabase>
    with _$ExerciseDaoMixin {
  /// Creates an [ExerciseDao].
  ExerciseDao(super.db);

  /// Watches all seeded exercises ordered by name.
  Stream<List<ExercisesTableData>> watchAll() {
    return (select(exercisesTable)..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  /// Returns all seeded exercises ordered by name.
  Future<List<ExercisesTableData>> getAll() {
    return (select(exercisesTable)..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Returns exercises targeting [bodyArea].
  Future<List<ExercisesTableData>> getByArea(String bodyArea) {
    return (select(exercisesTable)
          ..where((t) => t.bodyArea.equals(bodyArea))
          ..orderBy([(t) => OrderingTerm.asc(t.name)]))
        .get();
  }

  /// Returns a single exercise by [id], or `null` if not found.
  Future<ExercisesTableData?> getById(String id) {
    return (select(exercisesTable)..where((t) => t.id.equals(id)))
        .getSingleOrNull();
  }

  /// Inserts or updates exercises only when the incoming `contentVersion` is newer.
  Future<void> insertAllIfNewVersion(
    List<ExercisesTableCompanion> items,
  ) async {
    await transaction(() async {
      for (final item in items) {
        final id = item.id.value;
        final existing = await getById(id);
        if (existing == null ||
            item.contentVersion.value > existing.contentVersion) {
          await into(exercisesTable).insertOnConflictUpdate(item);
        }
      }
    });
  }
}
