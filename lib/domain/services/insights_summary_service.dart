import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';
import 'package:suvamove/domain/services/session_impact_service.dart';

/// Pure-Dart service computing Recovery Insights across pain logs, guided
/// sessions, and break schedules.
///
/// Reuses [PainTrendService], [SessionImpactService], and [BreakScheduler]
/// thresholds and helpers rather than duplicating core calculations.
class InsightsSummaryService {
  /// Creates an [InsightsSummaryService].
  const InsightsSummaryService({
    this._painTrendService = const PainTrendService(),
    this._sessionImpactService = const SessionImpactService(),
    this._breakScheduler = const BreakScheduler(),
  });

  /// Formats a stored body area key (camelCase or snake_case) into a friendly
  /// display label.
  static String areaLabel(String key) {
    if (key == 'all') return 'All areas';
    for (final value in BodyArea.values) {
      if (value.name == key) return value.label;
    }
    final normalized = key.replaceAll('_', ' ').trim();
    if (normalized.isEmpty) return 'Area';
    return normalized[0].toUpperCase() + normalized.substring(1);
  }

  /// Minimum logged pain entries required in a period before displaying a
  /// directional [TrendLabel].
  static const int minEntriesForTrend = 3;

  final PainTrendService _painTrendService;
  final SessionImpactService _sessionImpactService;
  final BreakScheduler _breakScheduler;

  /// Computes [AreaInsight] for [area] (`'all'` or a specific body area key)
  /// over [period] ending at [now].
  AreaInsight buildAreaInsight(
    List<PainRecord> entries, {
    required String area,
    required InsightsPeriod period,
    required DateTime now,
  }) {
    final currentRange = period.currentRange(now);
    final previousRange = period.previousRange(now);

    final areaFiltered = area == 'all'
        ? entries
        : entries.where((e) => e.bodyArea == area).toList();

    final currentEntries = areaFiltered.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(currentRange.start) && !t.isAfter(currentRange.end);
    }).toList();

    final trendSummary = _painTrendService.analyze(
      entries,
      bodyArea: area,
      periodDays: period.days,
      now: now,
    );

    final previousEntries = areaFiltered.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(previousRange.start) && t.isBefore(previousRange.end);
    }).toList();

    int? highest;
    int? lowest;
    for (final e in currentEntries) {
      if (highest == null || e.painLevel > highest) highest = e.painLevel;
      if (lowest == null || e.painLevel < lowest) lowest = e.painLevel;
    }

    final TrendLabel? gatedTrend = (currentEntries.length >= minEntriesForTrend &&
            previousEntries.isNotEmpty)
        ? trendSummary.trend
        : null;

    final dailySeries = _buildFullDailySeries(
      currentEntries,
      periodDays: period.days,
      nowUtc: now.toUtc(),
    );

    return AreaInsight(
      area: area,
      currentAverage: trendSummary.currentAverage,
      previousAverage: trendSummary.previousAverage,
      change: trendSummary.change,
      trend: gatedTrend,
      entryCount: currentEntries.length,
      highestLevel: highest,
      lowestLevel: lowest,
      dailySeries: dailySeries,
    );
  }

  /// Computes [SessionInsight] from [sessions] and [routineNamesById].
  ///
  /// Partial/incomplete sessions (`completedAt == null` or
  /// `exercisesCompleted < exercisesTotal`) are excluded from improvement
  /// averages and counted separately in [SessionInsight.partialSessionsCount].
  SessionInsight buildSessionInsight(
    List<SessionRecord> sessions, {
    required Map<String, String> routineNamesById,
    required DateTime now,
  }) {
    final nowUtc = now.toUtc();
    final monthStart = DateTime.utc(nowUtc.year, nowUtc.month, 1);
    final nextMonthStart = nowUtc.month == 12
        ? DateTime.utc(nowUtc.year + 1, 1, 1)
        : DateTime.utc(nowUtc.year, nowUtc.month + 1, 1);

    final completedSessions = <SessionRecord>[];
    var partialCount = 0;

    for (final s in sessions) {
      final isComplete = s.completedAt != null &&
          (s.exercisesTotal <= 0 || s.exercisesCompleted >= s.exercisesTotal);
      if (isComplete) {
        completedSessions.add(s);
      } else {
        partialCount++;
      }
    }

    final baseStats = _sessionImpactService.analyze(
      completedSessions,
      now: nowUtc,
    );

    // Month-scoped active minutes for completed sessions.
    var activeSecondsThisMonth = 0;
    for (final s in completedSessions) {
      final completed = s.completedAt!.toUtc();
      if (!completed.isBefore(monthStart) && completed.isBefore(nextMonthStart)) {
        final secs = completed.difference(s.startedAt.toUtc()).inSeconds;
        if (secs > 0) {
          activeSecondsThisMonth += secs;
        }
      }
    }

    // Most recently completed session.
    LastSessionInsight? lastSession;
    if (completedSessions.isNotEmpty) {
      final sorted = List<SessionRecord>.from(completedSessions)
        ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
      final latest = sorted.first;
      final rName = _routineName(latest.routineId, routineNamesById);
      final diff =
          latest.painAfter != null ? latest.painBefore - latest.painAfter! : null;
      lastSession = LastSessionInsight(
        sessionId: latest.id,
        routineId: latest.routineId,
        routineName: rName,
        bodyArea: latest.bodyArea,
        painBefore: latest.painBefore,
        painAfter: latest.painAfter,
        difference: diff,
        completedAt: latest.completedAt!.toUtc(),
      );
    }

    // Per-routine effectiveness & best single-session improvement.
    final countsByRoutine = <String, int>{};
    BestSessionImprovement? bestImprovement;

    for (final s in completedSessions) {
      if (s.painAfter == null) continue;
      final key = s.routineId ?? 'quick_reset';
      countsByRoutine[key] = (countsByRoutine[key] ?? 0) + 1;
      final drop = s.painBefore - s.painAfter!;
      if (drop > 0 &&
          (bestImprovement == null || drop > bestImprovement.improvement)) {
        bestImprovement = BestSessionImprovement(
          bodyArea: s.bodyArea,
          routineName: _routineName(s.routineId, routineNamesById),
          improvement: drop,
          completedAt: s.completedAt!.toUtc(),
        );
      }
    }

    final perRoutine = baseStats.averageImprovementByRoutine.entries
        .map(
          (entry) => RoutineEffectiveness(
            routineId: entry.key == 'quick_reset' ? 'quick-reset' : entry.key,
            routineName: _routineName(
              entry.key == 'quick_reset' ? null : entry.key,
              routineNamesById,
            ),
            averageImprovement: entry.value,
            sessionCount: countsByRoutine[entry.key] ?? 0,
          ),
        )
        .toList()
      ..sort((a, b) => b.averageImprovement.compareTo(a.averageImprovement));

    return SessionInsight(
      lastSession: lastSession,
      averageImprovementPerRoutine: perRoutine,
      bestImprovement: bestImprovement,
      sessionsThisMonth: baseStats.sessionsThisMonth,
      totalActiveMinutes: activeSecondsThisMonth ~/ 60,
      partialSessionsCount: partialCount,
    );
  }

  /// Computes weekly scheduled break reminders across enabled [schedules].
  BreakInsight buildBreakInsight(
    Iterable<BreakScheduleSpec> schedules, {
    required DateTime now,
  }) {
    final weekStart = DateTime(now.year, now.month, now.day, 0, 0);
    final weekEnd =
        DateTime(now.year, now.month, now.day + 6, 23, 59, 59);

    var total = 0;
    for (final s in schedules) {
      if (!s.enabled) continue;
      total += _breakScheduler.occurrencesBetween(s, weekStart, weekEnd).length;
    }

    return BreakInsight(scheduledRemindersPerWeek: total);
  }

  /// Builds the full [InsightsSummary] including up to 3 calm, non-diagnostic
  /// plain-language highlights.
  InsightsSummary buildSummary({
    required List<PainRecord> painEntries,
    required List<SessionRecord> sessions,
    required Iterable<BreakScheduleSpec> breakSchedules,
    required Map<String, String> routineNamesById,
    required InsightsPeriod period,
    required String selectedArea,
    required DateTime now,
  }) {
    final loggedAreas = painEntries.map((e) => e.bodyArea).toSet().toList()
      ..sort();

    final effectiveArea =
        (selectedArea == 'all' || loggedAreas.contains(selectedArea))
            ? selectedArea
            : 'all';

    final areaInsights = <String, AreaInsight>{
      for (final area in loggedAreas)
        area: buildAreaInsight(
          painEntries,
          area: area,
          period: period,
          now: now,
        ),
    };

    final selectedInsight = effectiveArea == 'all'
        ? buildAreaInsight(
            painEntries,
            area: 'all',
            period: period,
            now: now,
          )
        : areaInsights[effectiveArea]!;

    final sessionInsight = buildSessionInsight(
      sessions,
      routineNamesById: routineNamesById,
      now: now,
    );

    final breakInsight = buildBreakInsight(breakSchedules, now: now);

    final highlights = _buildHighlights(
      period: period,
      selectedAreaInsight: selectedInsight,
      areaInsights: areaInsights,
      sessionInsight: sessionInsight,
      breakInsight: breakInsight,
    );

    return InsightsSummary(
      period: period,
      selectedArea: effectiveArea,
      loggedAreas: loggedAreas,
      selectedAreaInsight: selectedInsight,
      areaInsights: areaInsights,
      sessionInsight: sessionInsight,
      breakInsight: breakInsight,
      highlights: highlights,
      totalPainEntries: painEntries.length,
      totalSessions: sessions.length,
    );
  }

  List<String> _buildHighlights({
    required InsightsPeriod period,
    required AreaInsight selectedAreaInsight,
    required Map<String, AreaInsight> areaInsights,
    required SessionInsight sessionInsight,
    required BreakInsight breakInsight,
  }) {
    final highlights = <String>[];
    final periodPhrase =
        period == InsightsPeriod.days7 ? 'last week' : 'the previous 30 days';

    // 1. Pain trend highlight (only when >= 3 entries and baseline exists).
    final trendTarget = selectedAreaInsight.trend != null
        ? selectedAreaInsight
        : areaInsights.values
            .where((a) => a.trend != null && a.change != null)
            .fold<AreaInsight?>(
              null,
              (best, next) =>
                  best == null || next.change!.abs() > best.change!.abs()
                      ? next
                      : best,
            );

    if (trendTarget != null &&
        trendTarget.trend != null &&
        trendTarget.change != null) {
      final areaLabel = trendTarget.area == 'all'
          ? 'Your logged pain'
          : 'Your logged ${InsightsSummaryService.areaLabel(trendTarget.area).toLowerCase()} pain';
      final delta = trendTarget.change!.abs();
      final deltaText = delta.toStringAsFixed(delta == delta.roundToDouble() ? 0 : 1);

      switch (trendTarget.trend!) {
        case TrendLabel.improving:
          highlights.add(
            '$areaLabel is down $deltaText points compared with $periodPhrase.',
          );
        case TrendLabel.steady:
          highlights.add(
            '$areaLabel has stayed steady compared with $periodPhrase.',
          );
        case TrendLabel.worse:
          highlights.add(
            '$areaLabel is up $deltaText points compared with $periodPhrase. Gentle pacing may help.',
          );
      }
    }

    // 2. Best single-session improvement highlight.
    final best = sessionInsight.bestImprovement;
    if (best != null && best.improvement > 0 && highlights.length < 3) {
      final areaText =
          InsightsSummaryService.areaLabel(best.bodyArea).toLowerCase();
      highlights.add(
        'Your best session eased your logged $areaText pain by ${best.improvement} points.',
      );
    }

    // 3. Routine effectiveness or consistency highlight.
    if (highlights.length < 3 &&
        sessionInsight.averageImprovementPerRoutine.isNotEmpty) {
      final top = sessionInsight.averageImprovementPerRoutine.first;
      if (top.averageImprovement > 0) {
        highlights.add(
          '${top.routineName} may be helpful for you — averaging ${top.averageImprovement.toStringAsFixed(1)} points lower across ${top.sessionCount} ${top.sessionCount == 1 ? 'session' : 'sessions'}.',
        );
      }
    }

    if (highlights.length < 3 && sessionInsight.sessionsThisMonth > 0) {
      final count = sessionInsight.sessionsThisMonth;
      highlights.add(
        'You completed $count ${count == 1 ? 'session' : 'sessions'} this month (${sessionInsight.totalActiveMinutes} active min).',
      );
    }

    if (highlights.length < 3 && breakInsight.scheduledRemindersPerWeek > 0) {
      highlights.add(
        'You have ${breakInsight.scheduledRemindersPerWeek} movement break reminders planned this week.',
      );
    }

    return highlights.take(3).toList();
  }

  List<DailyPainSlot> _buildFullDailySeries(
    List<PainRecord> entries, {
    required int periodDays,
    required DateTime nowUtc,
  }) {
    final grouped = <DateTime, List<int>>{};
    for (final e in entries) {
      final utc = e.loggedAt.toUtc();
      final day = DateTime.utc(utc.year, utc.month, utc.day);
      grouped.putIfAbsent(day, () => []).add(e.painLevel);
    }

    final todayUtc = DateTime.utc(nowUtc.year, nowUtc.month, nowUtc.day);
    final slots = <DailyPainSlot>[];
    for (var offset = periodDays - 1; offset >= 0; offset--) {
      final day = todayUtc.subtract(Duration(days: offset));
      final values = grouped[day];
      if (values == null || values.isEmpty) {
        slots.add(DailyPainSlot(day: day, averageLevel: null, entryCount: 0));
      } else {
        final avg = values.reduce((a, b) => a + b) / values.length;
        slots.add(
          DailyPainSlot(
            day: day,
            averageLevel: avg,
            entryCount: values.length,
          ),
        );
      }
    }
    return slots;
  }

  String _routineName(String? routineId, Map<String, String> routineNamesById) {
    if (routineId == null || routineId.isEmpty || routineId == 'quick-reset') {
      return 'Quick Reset';
    }
    return routineNamesById[routineId] ?? 'Mobility routine';
  }
}
