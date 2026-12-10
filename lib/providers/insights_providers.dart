import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Filter state for the Recovery Insights screen.
class InsightsFilterState {
  /// Creates an [InsightsFilterState].
  const InsightsFilterState({
    this.selectedArea = 'all',
    this.period = InsightsPeriod.days7,
  });

  /// Selected body area key, or `'all'` for all logged areas.
  final String selectedArea;

  /// Active comparison period (`days7` or `days30`).
  final InsightsPeriod period;

  /// Returns a copy with updated fields.
  InsightsFilterState copyWith({
    String? selectedArea,
    InsightsPeriod? period,
  }) {
    return InsightsFilterState(
      selectedArea: selectedArea ?? this.selectedArea,
      period: period ?? this.period,
    );
  }
}

/// Notifier holding the active Recovery Insights area and period filter.
class InsightsFilterNotifier extends Notifier<InsightsFilterState> {
  @override
  InsightsFilterState build() => const InsightsFilterState();

  /// Selects a body area key (or `'all'`).
  void selectArea(String area) {
    state = state.copyWith(selectedArea: area);
  }

  /// Selects the comparison [InsightsPeriod].
  void selectPeriod(InsightsPeriod period) {
    state = state.copyWith(period: period);
  }
}

/// Provides the active [InsightsFilterState].
final insightsFilterProvider =
    NotifierProvider<InsightsFilterNotifier, InsightsFilterState>(
  InsightsFilterNotifier.new,
);

/// Streams all non-deleted pain entries for Insights (independent of Pain
/// History screen filters).
final insightsPainEntriesProvider = StreamProvider<List<PainEntry>>((ref) {
  return ref.watch(painRepositoryProvider).watchAll();
});

List<PainRecord> _toPainRecords(List<PainEntry> entries) => entries
    .map(
      (e) => PainRecord(
        id: e.id,
        bodyArea: e.bodyArea,
        painLevel: e.painLevel,
        loggedAt: e.loggedAt,
      ),
    )
    .toList();

List<SessionRecord> _toSessionRecords(List<SessionLog> sessions) => sessions
    .map(
      (s) => SessionRecord(
        id: s.id,
        routineId: s.routineId,
        bodyArea: s.bodyArea,
        startedAt: s.startedAt,
        completedAt: s.completedAt,
        painBefore: s.painBefore,
        painAfter: s.painAfter,
        exercisesCompleted: s.exercisesCompleted,
        exercisesTotal: s.exercisesTotal,
      ),
    )
    .toList();

List<BreakScheduleSpec> _toBreakSpecs(List<BreakSchedule> schedules) =>
    schedules
        .map(
          (s) => BreakScheduleSpec(
            id: s.id,
            label: s.label,
            enabled: s.enabled,
            intervalMinutes: s.intervalMinutes,
            startMinuteOfDay: s.startMinuteOfDay,
            endMinuteOfDay: s.endMinuteOfDay,
            daysMask: s.daysMask,
            routineId: s.routineId,
          ),
        )
        .toList();

/// Computes [AreaInsight] for `({String area, InsightsPeriod period})`.
final areaInsightProvider = Provider.family<AsyncValue<AreaInsight>,
    ({String area, InsightsPeriod period})>((ref, args) {
  final painAsync = ref.watch(insightsPainEntriesProvider);
  final service = ref.watch(insightsSummaryServiceProvider);
  final now = ref.watch(clockProvider)();

  return painAsync.whenData(
    (entries) => service.buildAreaInsight(
      _toPainRecords(entries),
      area: args.area,
      period: args.period,
      now: now,
    ),
  );
});

/// Computes per-area [AreaInsight] map for all logged areas in [period].
final allAreasInsightProvider =
    Provider.family<AsyncValue<Map<String, AreaInsight>>, InsightsPeriod>(
        (ref, period) {
  final painAsync = ref.watch(insightsPainEntriesProvider);
  final service = ref.watch(insightsSummaryServiceProvider);
  final now = ref.watch(clockProvider)();

  return painAsync.whenData((entries) {
    final records = _toPainRecords(entries);
    final areas = records.map((e) => e.bodyArea).toSet().toList()..sort();
    return {
      for (final area in areas)
        area: service.buildAreaInsight(
          records,
          area: area,
          period: period,
          now: now,
        ),
    };
  });
});

/// Computes [SessionInsight] reactively from [sessionsProvider] and
/// [routineLibraryProvider].
final sessionInsightProvider = Provider<AsyncValue<SessionInsight>>((ref) {
  final sessionsAsync = ref.watch(sessionsProvider);
  final routines = ref.watch(routineLibraryProvider).asData?.value ?? const [];
  final service = ref.watch(insightsSummaryServiceProvider);
  final now = ref.watch(clockProvider)();

  final routineNames = <String, String>{
    for (final r in routines) r.id: r.name,
  };

  return sessionsAsync.whenData(
    (sessions) => service.buildSessionInsight(
      _toSessionRecords(sessions),
      routineNamesById: routineNames,
      now: now,
    ),
  );
});

/// Computes [BreakInsight] reactively from [breaksProvider].
final breakInsightProvider = Provider<AsyncValue<BreakInsight>>((ref) {
  final breaksAsync = ref.watch(breaksProvider);
  final service = ref.watch(insightsSummaryServiceProvider);
  final now = ref.watch(clockProvider)();

  return breaksAsync.whenData(
    (schedules) => service.buildBreakInsight(
      _toBreakSpecs(schedules),
      now: now,
    ),
  );
});

/// Provides the pure-Dart [InsightsE7Service].
final insightsE7ServiceProvider = Provider<InsightsE7Service>(
  (_) => const InsightsE7Service(),
);

/// Holds the active month `(year, month)` displayed by [SuvaPainCalendar].
class CalendarMonthNotifier extends Notifier<({int year, int month})> {
  @override
  ({int year, int month}) build() {
    final localNow = ref.read(clockProvider)().toLocal();
    return (year: localNow.year, month: localNow.month);
  }

  /// Navigates one month back.
  void previousMonth() {
    final cur = state;
    if (cur.month == 1) {
      state = (year: cur.year - 1, month: 12);
    } else {
      state = (year: cur.year, month: cur.month - 1);
    }
  }

  /// Navigates one month forward, capped at the current local month.
  void nextMonth() {
    final localNow = ref.read(clockProvider)().toLocal();
    final cur = state;
    if (cur.year > localNow.year ||
        (cur.year == localNow.year && cur.month >= localNow.month)) {
      return;
    }
    if (cur.month == 12) {
      state = (year: cur.year + 1, month: 1);
    } else {
      state = (year: cur.year, month: cur.month + 1);
    }
  }
}

/// Provides the selected calendar `(year, month)`.
final calendarMonthProvider =
    NotifierProvider<CalendarMonthNotifier, ({int year, int month})>(
  CalendarMonthNotifier.new,
);

List<CalendarPainInput> _toCalendarPainInputs(List<PainEntry> entries) {
  return entries
      .map(
        (e) => CalendarPainInput(
          id: e.id,
          bodyArea: e.bodyArea,
          painLevel: e.painLevel,
          painType: e.painType,
          triggers: PainTrigger.decodeJsonList(e.triggersJson),
          loggedAt: e.loggedAt,
        ),
      )
      .toList();
}

List<CalendarSessionInput> _toCalendarSessionInputs(
  List<SessionLog> sessions,
  Map<String, String> routineNames,
) {
  return sessions
      .map(
        (s) => CalendarSessionInput(
          id: s.id,
          title: s.routineId != null
              ? (routineNames[s.routineId!] ?? 'Guided session')
              : 'Quick Reset',
          bodyArea: s.bodyArea,
          startedAt: s.startedAt,
          completedAt: s.completedAt,
        ),
      )
      .toList();
}

/// Computes the [CalendarMonthGrid] for the active month and area filter.
final insightsCalendarGridProvider = Provider<CalendarMonthGrid>((ref) {
  final monthState = ref.watch(calendarMonthProvider);
  final filter = ref.watch(insightsFilterProvider);
  final painEntries = ref.watch(insightsPainEntriesProvider).asData?.value ??
      const <PainEntry>[];
  final sessions = ref.watch(sessionsProvider).asData?.value ??
      const <SessionLog>[];
  final routines = ref.watch(routineLibraryProvider).asData?.value ?? const [];
  final routineNames = <String, String>{
    for (final r in routines) r.id: r.name,
  };

  return ref.watch(insightsE7ServiceProvider).buildMonthGrid(
        year: monthState.year,
        month: monthState.month,
        entries: _toCalendarPainInputs(painEntries),
        sessions: _toCalendarSessionInputs(sessions, routineNames),
        selectedArea: filter.selectedArea,
      );
});

/// Computes up to 3 common trigger correlations meeting thresholds.
final commonTriggersProvider = Provider<List<TriggerCorrelationItem>>((ref) {
  final filter = ref.watch(insightsFilterProvider);
  final painEntries = ref.watch(insightsPainEntriesProvider).asData?.value ??
      const <PainEntry>[];

  return ref.watch(insightsE7ServiceProvider).computeCommonTriggers(
        _toCalendarPainInputs(painEntries),
        selectedArea: filter.selectedArea,
      );
});

/// Computes the `"This week"` recap summary.
final weeklyRecapProvider = Provider<WeeklyRecapSummary>((ref) {
  final filter = ref.watch(insightsFilterProvider);
  final painEntries = ref.watch(insightsPainEntriesProvider).asData?.value ??
      const <PainEntry>[];
  final sessions = ref.watch(sessionsProvider).asData?.value ??
      const <SessionLog>[];
  final routines = ref.watch(routineLibraryProvider).asData?.value ?? const [];
  final routineNames = <String, String>{
    for (final r in routines) r.id: r.name,
  };
  final now = ref.watch(clockProvider)();

  return ref.watch(insightsE7ServiceProvider).buildWeeklyRecap(
        entries: _toCalendarPainInputs(painEntries),
        sessions: _toCalendarSessionInputs(sessions, routineNames),
        now: now,
        selectedArea: filter.selectedArea,
      );
});

/// Combines pain logs, sessions, routines, and break schedules into a live
/// [InsightsSummary] for [InsightsScreen].
final insightsSummaryProvider = Provider<AsyncValue<InsightsSummary>>((ref) {
  final painAsync = ref.watch(insightsPainEntriesProvider);
  final sessionsAsync = ref.watch(sessionsProvider);
  final breaksAsync = ref.watch(breaksProvider);
  final routines = ref.watch(routineLibraryProvider).asData?.value ?? const [];
  final filter = ref.watch(insightsFilterProvider);
  final service = ref.watch(insightsSummaryServiceProvider);
  final now = ref.watch(clockProvider)();

  if (painAsync.hasError) {
    return AsyncError(painAsync.error!, painAsync.stackTrace!);
  }
  if (sessionsAsync.hasError) {
    return AsyncError(sessionsAsync.error!, sessionsAsync.stackTrace!);
  }
  if (painAsync.isLoading || sessionsAsync.isLoading) {
    return const AsyncLoading();
  }

  final painEntries = painAsync.asData?.value ?? const [];
  final sessions = sessionsAsync.asData?.value ?? const [];
  final breaks = breaksAsync.asData?.value ?? const [];
  final routineNames = <String, String>{
    for (final r in routines) r.id: r.name,
  };

  return AsyncData(
    service.buildSummary(
      painEntries: _toPainRecords(painEntries),
      sessions: _toSessionRecords(sessions),
      breakSchedules: _toBreakSpecs(breaks),
      routineNamesById: routineNames,
      period: filter.period,
      selectedArea: filter.selectedArea,
      now: now,
    ),
  );
});
