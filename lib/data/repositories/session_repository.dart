import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/session_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

/// Offline-first repository for guided mobility session logs.
class SessionRepository {
  /// Creates a [SessionRepository].
  SessionRepository({
    required this.sessionDao,
    required this.getCurrentUserId,
    required this.uuid,
    required this.clock,
    required this.syncRequester,
  });

  /// Local Drift DAO.
  final SessionDao sessionDao;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// UUID v4 generator.
  final Uuid uuid;

  /// UTC clock provider.
  final DateTime Function() clock;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches non-deleted session logs within an optional date range.
  Stream<List<SessionLog>> watchByDateRange({
    DateTime? from,
    DateTime? to,
  }) {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return sessionDao.watchAll(uid).map((rows) {
      return rows.where((row) {
        if (from != null && row.startedAt.isBefore(from)) return false;
        if (to != null && row.startedAt.isAfter(to)) return false;
        return true;
      }).toList();
    });
  }

  /// Watches the most recent [limit] non-deleted sessions.
  Stream<List<SessionLog>> watchRecent({int limit = 20}) {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return sessionDao.watchAll(uid).map(
          (rows) => rows.take(limit).toList(),
        );
  }

  /// Starts a new guided session with [painBefore] and requests sync.
  Future<Result<SessionLog>> startSession({
    String? routineId,
    required String bodyArea,
    required int painBefore,
    required int exercisesTotal,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final errors = <String, String>{};
    final areaErr = Validators.requiredField(bodyArea, fieldName: 'Body area');
    if (areaErr != null) errors['bodyArea'] = areaErr;
    final painErr = Validators.painLevel(painBefore);
    if (painErr != null) errors['painBefore'] = painErr;
    if (exercisesTotal < 0) {
      errors['exercisesTotal'] = 'Exercise count must be non-negative.';
    }
    if (errors.isNotEmpty) {
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    try {
      final now = clock().toUtc();
      final id = uuid.v4();
      final row = SessionLog(
        id: id,
        userId: uid,
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: SyncStatus.pending.value,
        syncAttempts: 0,
        lastError: null,
        routineId: routineId,
        bodyArea: bodyArea.trim(),
        startedAt: now,
        completedAt: null,
        painBefore: painBefore,
        painAfter: null,
        exercisesCompleted: 0,
        exercisesTotal: exercisesTotal,
        skippedJson: null,
      );

      await sessionDao.insertSession(
        SessionLogsCompanion.insert(
          id: row.id,
          userId: row.userId,
          createdAt: row.createdAt,
          updatedAt: row.updatedAt,
          syncStatus: Value(row.syncStatus),
          routineId: Value(row.routineId),
          bodyArea: row.bodyArea,
          startedAt: row.startedAt,
          painBefore: row.painBefore,
          exercisesCompleted: row.exercisesCompleted,
          exercisesTotal: row.exercisesTotal,
        ),
      );
      syncRequester.requestSync();
      return Success(row);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Completes an active session with [painAfter], [exercisesCompleted],
  /// optional updated [exercisesTotal] (when extended), and
  /// [skippedExerciseIds].
  Future<Result<SessionLog>> completeSession({
    required String sessionId,
    required int painAfter,
    required int exercisesCompleted,
    int? exercisesTotal,
    List<String> skippedExerciseIds = const [],
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final painErr = Validators.painLevel(painAfter);
    if (painErr != null) {
      return Failure(ValidationFailure(fieldErrors: {'painAfter': painErr}));
    }
    if (exercisesCompleted < 0) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {
            'exercisesCompleted': 'Completed count must be non-negative.',
          },
        ),
      );
    }

    try {
      final existing = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId) & t.userId.equals(uid)))
          .getSingleOrNull();
      if (existing == null) return const Failure(NotFoundFailure());

      final now = clock().toUtc();
      await sessionDao.updateSession(
        SessionLogsCompanion(
          id: Value(sessionId),
          completedAt: Value(now),
          painAfter: Value(painAfter),
          exercisesCompleted: Value(exercisesCompleted),
          exercisesTotal: exercisesTotal != null
              ? Value(exercisesTotal)
              : const Value.absent(),
          skippedJson: Value(
            SessionLogRemoteSource.encodeSkippedJson(skippedExerciseIds),
          ),
        ),
      );
      syncRequester.requestSync();
      final updated = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return Success(updated);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Extends an existing [SessionLog] with an updated [exercisesTotal] when
  /// the user chooses `"Add 1 minute"` (without creating a new log).
  Future<Result<SessionLog>> extendSession({
    required String sessionId,
    required int exercisesTotal,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    try {
      final existing = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId) & t.userId.equals(uid)))
          .getSingleOrNull();
      if (existing == null) return const Failure(NotFoundFailure());

      await sessionDao.updateSession(
        SessionLogsCompanion(
          id: Value(sessionId),
          exercisesTotal: Value(exercisesTotal),
        ),
      );
      syncRequester.requestSync();
      final updated = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return Success(updated);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Records partial progress for a cancelled session without setting `painAfter`.
  Future<Result<SessionLog>> cancelSession({
    required String sessionId,
    required int exercisesCompleted,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    if (exercisesCompleted < 0) {
      return const Failure(
        ValidationFailure(
          fieldErrors: {
            'exercisesCompleted': 'Completed count must be non-negative.',
          },
        ),
      );
    }

    try {
      final existing = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId) & t.userId.equals(uid)))
          .getSingleOrNull();
      if (existing == null) return const Failure(NotFoundFailure());

      await sessionDao.updateSession(
        SessionLogsCompanion(
          id: Value(sessionId),
          exercisesCompleted: Value(exercisesCompleted),
        ),
      );
      syncRequester.requestSync();
      final updated = await (sessionDao.select(sessionDao.sessionLogs)
            ..where((t) => t.id.equals(sessionId)))
          .getSingle();
      return Success(updated);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }
}
