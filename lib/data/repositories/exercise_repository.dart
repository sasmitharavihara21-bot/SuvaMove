import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/exercise_dao.dart';

/// Read-only repository for seeded mobility exercises.
class ExerciseRepository {
  /// Creates an [ExerciseRepository].
  ExerciseRepository({required this.exerciseDao});

  /// Local Drift DAO.
  final ExerciseDao exerciseDao;

  /// Watches all exercises ordered by name.
  Stream<List<ExercisesTableData>> watchAll() => exerciseDao.watchAll();

  /// Watches exercises filtered by [bodyArea].
  Stream<List<ExercisesTableData>> watchByArea(String bodyArea) {
    return exerciseDao.watchAll().map(
          (list) => list.where((e) => e.bodyArea == bodyArea).toList(),
        );
  }

  /// Fetches a single exercise by [id].
  Future<Result<ExercisesTableData?>> getById(String id) async {
    try {
      return Success(await exerciseDao.getById(id));
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Searches exercises by [query] and optional [bodyArea].
  Future<Result<List<ExercisesTableData>>> search(
    String query, {
    String? bodyArea,
  }) async {
    try {
      final all = bodyArea != null && bodyArea.isNotEmpty
          ? await exerciseDao.getByArea(bodyArea)
          : await exerciseDao.getAll();
      final q = query.trim().toLowerCase();
      if (q.isEmpty) return Success(all);
      return Success(
        all
            .where(
              (e) =>
                  e.name.toLowerCase().contains(q) ||
                  e.bodyArea.toLowerCase().contains(q),
            )
            .toList(),
      );
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }
}
