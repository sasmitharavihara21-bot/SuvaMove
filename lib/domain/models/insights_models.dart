import 'package:suvamove/domain/services/pain_trend_service.dart';

/// Time window selectable on the Recovery Insights screen.
enum InsightsPeriod {
  /// Last 7 days.
  days7(7, '7 days'),

  /// Last 30 days.
  days30(30, '30 days');

  const InsightsPeriod(this.days, this.label);

  /// Number of calendar days in this period.
  final int days;

  /// Human-readable chip label.
  final String label;

  /// Inclusive UTC date range for the current period ending at [now].
  InsightsDateRange currentRange(DateTime now) {
    final endUtc = now.toUtc();
    final startUtc = endUtc.subtract(Duration(days: days));
    return InsightsDateRange(start: startUtc, end: endUtc);
  }

  /// Half-open UTC date range `[start, end)` for the immediately preceding
  /// period of equal length.
  InsightsDateRange previousRange(DateTime now) {
    final current = currentRange(now);
    final prevStart = current.start.subtract(Duration(days: days));
    return InsightsDateRange(start: prevStart, end: current.start);
  }
}

/// Pair of UTC timestamps defining an insights comparison window.
class InsightsDateRange {
  /// Creates an [InsightsDateRange].
  const InsightsDateRange({
    required this.start,
    required this.end,
  });

  /// Window start (UTC).
  final DateTime start;

  /// Window end (UTC).
  final DateTime end;
}

/// One calendar day in a pain trend series; [averageLevel] is `null` when
/// no pain check-ins were logged on [day].
class DailyPainSlot {
  /// Creates a [DailyPainSlot].
  const DailyPainSlot({
    required this.day,
    required this.averageLevel,
    required this.entryCount,
  });

  /// UTC calendar day (midnight).
  final DateTime day;

  /// Mean pain level (`0..10`) on [day], or `null` if missing.
  final double? averageLevel;

  /// Number of logged check-ins on [day].
  final int entryCount;
}

/// Aggregated pain trend metrics for a single area (or `'all'`).
class AreaInsight {
  /// Creates an [AreaInsight].
  const AreaInsight({
    required this.area,
    required this.currentAverage,
    required this.previousAverage,
    required this.change,
    required this.trend,
    required this.entryCount,
    required this.highestLevel,
    required this.lowestLevel,
    required this.dailySeries,
  });

  /// Body area key (or `'all'`).
  final String area;

  /// Mean pain in the current period, or `null` if no entries exist.
  final double? currentAverage;

  /// Mean pain in the previous period, or `null` if no entries exist.
  final double? previousAverage;

  /// `currentAverage - previousAverage`, or `null` when unavailable.
  final double? change;

  /// Trend classification, or `null` when fewer than 3 entries exist in the
  /// current period or no previous period baseline exists.
  final TrendLabel? trend;

  /// Number of pain entries in the current period.
  final int entryCount;

  /// Highest pain level logged in the current period, if any.
  final int? highestLevel;

  /// Lowest pain level logged in the current period, if any.
  final int? lowestLevel;

  /// Fixed-length chronological series covering every day in the period
  /// (`averageLevel == null` for days with no entries).
  final List<DailyPainSlot> dailySeries;

  /// Whether at least 3 entries exist in the current period for trend display.
  bool get hasEnoughDataForTrend => entryCount >= 3;
}

/// Summary of the most recently completed guided session.
class LastSessionInsight {
  /// Creates a [LastSessionInsight].
  const LastSessionInsight({
    required this.sessionId,
    required this.routineId,
    required this.routineName,
    required this.bodyArea,
    required this.painBefore,
    required this.painAfter,
    required this.difference,
    required this.completedAt,
  });

  /// Session log ID.
  final String sessionId;

  /// Linked routine ID, or `null` for Quick Reset.
  final String? routineId;

  /// Friendly routine name (or `'Quick Reset'`).
  final String routineName;

  /// Target body area key.
  final String bodyArea;

  /// Logged pain before session (0–10).
  final int painBefore;

  /// Logged pain after session (0–10), if recorded.
  final int? painAfter;

  /// `painBefore - painAfter` (positive means pain decreased), or `null`.
  final int? difference;

  /// Completion timestamp (UTC).
  final DateTime completedAt;
}

/// Average pain reduction for a specific routine across completed sessions.
class RoutineEffectiveness {
  /// Creates a [RoutineEffectiveness].
  const RoutineEffectiveness({
    required this.routineId,
    required this.routineName,
    required this.averageImprovement,
    required this.sessionCount,
  });

  /// Routine ID (or `'quick-reset'`).
  final String routineId;

  /// Routine display name.
  final String routineName;

  /// Mean `painBefore - painAfter` across completed sessions with post-check.
  final double averageImprovement;

  /// Number of completed sessions included in [averageImprovement].
  final int sessionCount;
}

/// Largest single-session pain reduction recorded.
class BestSessionImprovement {
  /// Creates a [BestSessionImprovement].
  const BestSessionImprovement({
    required this.bodyArea,
    required this.routineName,
    required this.improvement,
    required this.completedAt,
  });

  /// Target body area key.
  final String bodyArea;

  /// Routine display name.
  final String routineName;

  /// Pain drop (`painBefore - painAfter`).
  final int improvement;

  /// Completion timestamp (UTC).
  final DateTime completedAt;
}

/// Aggregated guided session insights.
class SessionInsight {
  /// Creates a [SessionInsight].
  const SessionInsight({
    required this.lastSession,
    required this.averageImprovementPerRoutine,
    required this.bestImprovement,
    required this.sessionsThisMonth,
    required this.totalActiveMinutes,
    required this.partialSessionsCount,
  });

  /// Most recently completed session, if any.
  final LastSessionInsight? lastSession;

  /// Routines ordered by descending [RoutineEffectiveness.averageImprovement].
  final List<RoutineEffectiveness> averageImprovementPerRoutine;

  /// Best single-session pain drop this month (or overall if none this month).
  final BestSessionImprovement? bestImprovement;

  /// Completed sessions in the current UTC calendar month.
  final int sessionsThisMonth;

  /// Total completed exercise minutes in the current UTC calendar month.
  final int totalActiveMinutes;

  /// Count of partial/incomplete sessions (excluded from improvement averages).
  final int partialSessionsCount;
}

/// Summary of scheduled movement break reminders.
class BreakInsight {
  /// Creates a [BreakInsight].
  const BreakInsight({
    required this.scheduledRemindersPerWeek,
    this.sessionsFromReminders,
  });

  /// Total reminders planned over a 7-day week across enabled schedules.
  final int scheduledRemindersPerWeek;

  /// Optional count of sessions launched from reminders (null when untracked).
  final int? sessionsFromReminders;
}

/// Complete view-ready domain bundle for the Recovery Insights screen.
class InsightsSummary {
  /// Creates an [InsightsSummary].
  const InsightsSummary({
    required this.period,
    required this.selectedArea,
    required this.loggedAreas,
    required this.selectedAreaInsight,
    required this.areaInsights,
    required this.sessionInsight,
    required this.breakInsight,
    required this.highlights,
    required this.totalPainEntries,
    required this.totalSessions,
  });

  /// Active comparison period.
  final InsightsPeriod period;

  /// Active body area key, or `'all'`.
  final String selectedArea;

  /// Distinct body areas the user has logged at least once.
  final List<String> loggedAreas;

  /// Pain insight for [selectedArea].
  final AreaInsight selectedAreaInsight;

  /// Per-area pain insights for every area in [loggedAreas].
  final Map<String, AreaInsight> areaInsights;

  /// Guided session impact metrics.
  final SessionInsight sessionInsight;

  /// Break planner weekly summary.
  final BreakInsight breakInsight;

  /// Up to 3 calm, non-diagnostic plain-language highlights.
  final List<String> highlights;

  /// Total pain entries across all time.
  final int totalPainEntries;

  /// Total sessions across all time.
  final int totalSessions;

  /// True when the user has logged neither pain entries nor sessions.
  bool get isCompletelyEmpty => totalPainEntries == 0 && totalSessions == 0;
}
