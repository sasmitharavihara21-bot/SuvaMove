import 'package:suvamove/domain/models/body_enums.dart';

/// Pure-Dart pain input for [InsightsE7Service].
class CalendarPainInput {
  /// Creates a [CalendarPainInput].
  const CalendarPainInput({
    required this.id,
    required this.bodyArea,
    required this.painLevel,
    required this.painType,
    required this.triggers,
    required this.loggedAt,
  });

  /// Entry ID.
  final String id;

  /// Body area key.
  final String bodyArea;

  /// Pain intensity (0–10).
  final int painLevel;

  /// Pain type key.
  final String painType;

  /// Trigger keys attached to this entry.
  final List<String> triggers;

  /// Timestamp when logged.
  final DateTime loggedAt;
}

/// Pure-Dart session input for [InsightsE7Service].
class CalendarSessionInput {
  /// Creates a [CalendarSessionInput].
  const CalendarSessionInput({
    required this.id,
    required this.title,
    required this.bodyArea,
    required this.startedAt,
    required this.completedAt,
  });

  /// Session ID.
  final String id;

  /// Display title (routine name or `"Quick Reset"`).
  final String title;

  /// Target body area key.
  final String bodyArea;

  /// Session start timestamp.
  final DateTime startedAt;

  /// Session completion timestamp, or `null` if incomplete.
  final DateTime? completedAt;

  /// Active minutes rounded to at least 1 minute when completed.
  int get activeMinutes {
    final end = completedAt;
    if (end == null) return 0;
    final mins = end.difference(startedAt).inMinutes;
    return mins < 1 ? 1 : mins;
  }
}

/// Aggregated summary for a single calendar day.
class CalendarDaySummary {
  /// Creates a [CalendarDaySummary].
  const CalendarDaySummary({
    required this.date,
    required this.averagePain,
    required this.entries,
    required this.sessions,
  });

  /// Local calendar date (midnight).
  final DateTime date;

  /// Average pain level across [entries], or `null` when [entries] is empty.
  final double? averagePain;

  /// Pain entries logged on [date].
  final List<CalendarPainInput> entries;

  /// Sessions started/completed on [date].
  final List<CalendarSessionInput> sessions;

  /// Number of pain entries on [date].
  int get entryCount => entries.length;

  /// Number of sessions on [date].
  int get sessionCount => sessions.length;
}

/// Full month grid built by [InsightsE7Service.buildMonthGrid].
class CalendarMonthGrid {
  /// Creates a [CalendarMonthGrid].
  const CalendarMonthGrid({
    required this.year,
    required this.month,
    required this.leadingEmptyDays,
    required this.days,
  });

  /// Calendar year.
  final int year;

  /// Calendar month (1–12).
  final int month;

  /// Number of blank cells before day 1 (Monday = 0 .. Sunday = 6).
  final int leadingEmptyDays;

  /// Ordered summaries for every day `1..daysInMonth`.
  final List<CalendarDaySummary> days;
}

/// Trigger tag correlation item shown in the `"Common triggers"` card.
class TriggerCorrelationItem {
  /// Creates a [TriggerCorrelationItem].
  const TriggerCorrelationItem({
    required this.triggerKey,
    required this.label,
    required this.withTagAverage,
    required this.withoutTagAverage,
    required this.entryCountWithTag,
  });

  /// Canonical trigger key.
  final String triggerKey;

  /// Display label.
  final String label;

  /// Average pain on entries tagged with [triggerKey].
  final double withTagAverage;

  /// Average pain on entries without [triggerKey].
  final double withoutTagAverage;

  /// Number of entries containing [triggerKey].
  final int entryCountWithTag;

  /// Difference (`withTagAverage - withoutTagAverage`).
  double get difference => withTagAverage - withoutTagAverage;
}

/// `"This week"` recap summary.
class WeeklyRecapSummary {
  /// Creates a [WeeklyRecapSummary].
  const WeeklyRecapSummary({
    required this.sessionsCompleted,
    required this.activeMinutes,
    required this.painChangeVsLastWeek,
    required this.highlight,
    required this.hasEnoughData,
  });

  /// Completed sessions during the current 7-day window.
  final int sessionsCompleted;

  /// Active minutes across completed sessions in the current 7-day window.
  final int activeMinutes;

  /// Change in average pain (`thisWeek - lastWeek`), or `null` if either week
  /// has no pain entries.
  final double? painChangeVsLastWeek;

  /// Single gentle highlight sentence.
  final String highlight;

  /// Whether there is enough data to show the recap card.
  final bool hasEnoughData;
}

/// Pure-Dart service powering Task E7 Insights (pain calendar, common
/// triggers, and weekly recap).
class InsightsE7Service {
  /// Creates an [InsightsE7Service].
  const InsightsE7Service();

  /// Minimum entries required for a trigger tag to be surfaced.
  static const int minTriggerEntries = 5;

  /// Minimum average pain difference required for a trigger tag to be surfaced.
  static const double minTriggerDifference = 1.5;

  /// Maximum trigger correlations returned.
  static const int maxTriggerItems = 3;

  /// Builds a Monday-first [CalendarMonthGrid] for [year]/[month].
  CalendarMonthGrid buildMonthGrid({
    required int year,
    required int month,
    required List<CalendarPainInput> entries,
    required List<CalendarSessionInput> sessions,
    String selectedArea = 'all',
  }) {
    final firstOfMonth = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leadingEmpty = firstOfMonth.weekday - DateTime.monday;

    final entriesByDay = <int, List<CalendarPainInput>>{};
    for (final e in entries) {
      if (selectedArea != 'all' && e.bodyArea != selectedArea) continue;
      final local = e.loggedAt.toLocal();
      if (local.year == year && local.month == month) {
        (entriesByDay[local.day] ??= []).add(e);
      }
    }

    final sessionsByDay = <int, List<CalendarSessionInput>>{};
    for (final s in sessions) {
      if (selectedArea != 'all' && s.bodyArea != selectedArea) continue;
      final local = (s.completedAt ?? s.startedAt).toLocal();
      if (local.year == year && local.month == month) {
        (sessionsByDay[local.day] ??= []).add(s);
      }
    }

    final days = <CalendarDaySummary>[];
    for (var day = 1; day <= daysInMonth; day++) {
      final dayEntries = entriesByDay[day] ?? const [];
      final daySessions = sessionsByDay[day] ?? const [];
      final avg = dayEntries.isEmpty
          ? null
          : dayEntries.fold<int>(0, (sum, e) => sum + e.painLevel) /
              dayEntries.length;
      days.add(
        CalendarDaySummary(
          date: DateTime(year, month, day),
          averagePain: avg,
          entries: List.unmodifiable(dayEntries),
          sessions: List.unmodifiable(daySessions),
        ),
      );
    }

    return CalendarMonthGrid(
      year: year,
      month: month,
      leadingEmptyDays: leadingEmpty,
      days: List.unmodifiable(days),
    );
  }

  /// Identifies up to 3 trigger tags where entries with the tag average at
  /// least [minTriggerDifference] (1.5) higher pain than entries without it,
  /// and the tag appears on at least [minTriggerEntries] (5) entries.
  List<TriggerCorrelationItem> computeCommonTriggers(
    List<CalendarPainInput> entries, {
    String selectedArea = 'all',
  }) {
    final filtered = selectedArea == 'all'
        ? entries
        : entries.where((e) => e.bodyArea == selectedArea).toList();
    if (filtered.isEmpty) return const [];

    final tagKeys = <String>{};
    for (final e in filtered) {
      tagKeys.addAll(e.triggers);
    }

    final items = <TriggerCorrelationItem>[];
    for (final key in tagKeys) {
      final withTag = <int>[];
      final withoutTag = <int>[];
      for (final e in filtered) {
        if (e.triggers.contains(key)) {
          withTag.add(e.painLevel);
        } else {
          withoutTag.add(e.painLevel);
        }
      }
      if (withTag.length < minTriggerEntries || withoutTag.isEmpty) continue;

      final withAvg =
          withTag.reduce((a, b) => a + b) / withTag.length;
      final withoutAvg =
          withoutTag.reduce((a, b) => a + b) / withoutTag.length;
      final diff = withAvg - withoutAvg;
      if (diff + 1e-9 < minTriggerDifference) continue;

      final label = PainTrigger.tryParse(key)?.label ?? key;
      items.add(
        TriggerCorrelationItem(
          triggerKey: key,
          label: label,
          withTagAverage: withAvg,
          withoutTagAverage: withoutAvg,
          entryCountWithTag: withTag.length,
        ),
      );
    }

    items.sort((a, b) {
      final cmp = b.difference.compareTo(a.difference);
      if (cmp != 0) return cmp;
      return a.label.compareTo(b.label);
    });
    return items.take(maxTriggerItems).toList();
  }

  /// Builds the `"This week"` recap for the 7-day window ending on [now]'s
  /// local calendar day.
  WeeklyRecapSummary buildWeeklyRecap({
    required List<CalendarPainInput> entries,
    required List<CalendarSessionInput> sessions,
    required DateTime now,
    String selectedArea = 'all',
  }) {
    final localNow = now.toLocal();
    final todayStart = DateTime(localNow.year, localNow.month, localNow.day);
    final thisWeekStart = todayStart.subtract(const Duration(days: 6));
    final tomorrowStart = todayStart.add(const Duration(days: 1));
    final lastWeekStart = thisWeekStart.subtract(const Duration(days: 7));

    final thisWeekSessions = sessions.where((s) {
      if (selectedArea != 'all' && s.bodyArea != selectedArea) return false;
      final done = s.completedAt?.toLocal();
      if (done == null) return false;
      return !done.isBefore(thisWeekStart) && done.isBefore(tomorrowStart);
    }).toList();

    final sessionsCompleted = thisWeekSessions.length;
    final activeMinutes = thisWeekSessions.fold<int>(
      0,
      (sum, s) => sum + s.activeMinutes,
    );

    final thisWeekPain = <int>[];
    final lastWeekPain = <int>[];
    for (final e in entries) {
      if (selectedArea != 'all' && e.bodyArea != selectedArea) continue;
      final local = e.loggedAt.toLocal();
      if (!local.isBefore(thisWeekStart) && local.isBefore(tomorrowStart)) {
        thisWeekPain.add(e.painLevel);
      } else if (!local.isBefore(lastWeekStart) &&
          local.isBefore(thisWeekStart)) {
        lastWeekPain.add(e.painLevel);
      }
    }

    final hasEnoughData = sessionsCompleted > 0 || thisWeekPain.length >= 2;
    if (!hasEnoughData) {
      return const WeeklyRecapSummary(
        sessionsCompleted: 0,
        activeMinutes: 0,
        painChangeVsLastWeek: null,
        highlight: '',
        hasEnoughData: false,
      );
    }

    double? painChange;
    if (thisWeekPain.isNotEmpty && lastWeekPain.isNotEmpty) {
      final thisAvg =
          thisWeekPain.reduce((a, b) => a + b) / thisWeekPain.length;
      final lastAvg =
          lastWeekPain.reduce((a, b) => a + b) / lastWeekPain.length;
      painChange = thisAvg - lastAvg;
    }

    final String highlight;
    if (painChange != null && painChange <= -0.5) {
      highlight =
          'Average discomfort eased by ${painChange.abs().toStringAsFixed(1)} points compared to last week.';
    } else if (sessionsCompleted >= 3) {
      highlight =
          'Nice consistency — you completed $sessionsCompleted guided sessions this week.';
    } else if (sessionsCompleted > 0) {
      highlight =
          'Every short break counts — $activeMinutes active ${activeMinutes == 1 ? 'minute' : 'minutes'} logged this week.';
    } else {
      highlight = 'Consistent check-ins help spot gentle patterns over time.';
    }

    return WeeklyRecapSummary(
      sessionsCompleted: sessionsCompleted,
      activeMinutes: activeMinutes,
      painChangeVsLastWeek: painChange,
      highlight: highlight,
      hasEnoughData: true,
    );
  }
}
