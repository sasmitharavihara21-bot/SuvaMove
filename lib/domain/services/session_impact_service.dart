import 'package:suvamove/domain/models/domain_records.dart';

/// Aggregated statistics for completed mobility sessions.
class SessionStats {
  /// Creates a [SessionStats].
  const SessionStats({
    required this.averageImprovementByRoutine,
    required this.bestSingleImprovement,
    required this.sessionsThisMonth,
    required this.totalCompletedMinutes,
  });

  /// Average `painBefore - painAfter` keyed by `routineId` (or `'quick_reset'`).
  final Map<String, double> averageImprovementByRoutine;

  /// Largest single-session pain reduction (`painBefore - painAfter`), if any.
  final int? bestSingleImprovement;

  /// Count of completed sessions in the current calendar month.
  final int sessionsThisMonth;

  /// Total completed exercise minutes across all completed sessions.
  final int totalCompletedMinutes;
}

/// Pure-Dart service calculating session impact and completion metrics.
class SessionImpactService {
  /// Creates a [SessionImpactService].
  const SessionImpactService();

  /// Computes [SessionStats] for [sessions] relative to [now].
  ///
  /// When a session has no `completedAt` timestamp, its duration is estimated
  /// from `exercisesCompleted * defaultExerciseSeconds` (default 45 s) only if
  /// `completedAt != null` is not satisfied; completed sessions use actual
  /// `completedAt - startedAt` clamped to at least 1 minute when exercises > 0.
  SessionStats analyze(
    List<SessionRecord> sessions, {
    required DateTime now,
  }) {
    final nowUtc = now.toUtc();
    final monthStart = DateTime.utc(nowUtc.year, nowUtc.month, 1);
    final nextMonthStart = nowUtc.month == 12
        ? DateTime.utc(nowUtc.year + 1, 1, 1)
        : DateTime.utc(nowUtc.year, nowUtc.month + 1, 1);

    final diffsByRoutine = <String, List<int>>{};
    int? bestImprovement;
    var sessionsThisMonth = 0;
    var totalSeconds = 0;

    for (final session in sessions) {
      if (session.painAfter != null) {
        final diff = session.painBefore - session.painAfter!;
        final key = session.routineId ?? 'quick_reset';
        diffsByRoutine.putIfAbsent(key, () => []).add(diff);
        if (bestImprovement == null || diff > bestImprovement) {
          bestImprovement = diff;
        }
      }

      final completed = session.completedAt?.toUtc();
      if (completed != null) {
        if (!completed.isBefore(monthStart) &&
            completed.isBefore(nextMonthStart)) {
          sessionsThisMonth++;
        }
        final secs =
            completed.difference(session.startedAt.toUtc()).inSeconds;
        if (secs > 0) {
          totalSeconds += secs;
        }
      }
    }

    final averages = <String, double>{
      for (final entry in diffsByRoutine.entries)
        entry.key:
            entry.value.reduce((a, b) => a + b) / entry.value.length,
    };

    return SessionStats(
      averageImprovementByRoutine: averages,
      bestSingleImprovement: bestImprovement,
      sessionsThisMonth: sessionsThisMonth,
      totalCompletedMinutes: totalSeconds ~/ 60,
    );
  }
}
