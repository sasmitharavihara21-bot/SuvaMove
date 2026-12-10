import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/services/routine_discovery_service.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Duration bucket filter for the Routine Library.
enum RoutineDurationBucket {
  all('Any length'),
  under5Min('Under 5 min'),
  fiveTo10Min('5–10 min'),
  over10Min('Over 10 min');

  const RoutineDurationBucket(this.label);

  /// User-facing label.
  final String label;
}

/// Active tab in the Routine Library.
enum RoutineLibraryTab {
  presets('Presets'),
  myRoutines('My routines');

  const RoutineLibraryTab(this.label);

  /// User-facing label.
  final String label;
}

/// Filter state for [RoutinesScreen].
class RoutineLibraryFilterState {
  /// Creates a [RoutineLibraryFilterState].
  const RoutineLibraryFilterState({
    this.searchQuery = '',
    this.targetArea,
    this.quickTimeFilter,
    this.durationBucket = RoutineDurationBucket.all,
    this.level,
    this.favouritesOnly = false,
    this.sortOrder = RoutineSortOrder.recommended,
    this.tab = RoutineLibraryTab.presets,
  });

  /// Search text matching routine name, target area, or description.
  final String searchQuery;

  /// Selected [BodyArea.name], or `null` for all areas.
  final String? targetArea;

  /// Quick duration chip selection (`3 min`, `5 min`, `10 min`), or `null`.
  final RoutineQuickTimeFilter? quickTimeFilter;

  /// Selected duration bucket.
  final RoutineDurationBucket durationBucket;

  /// Selected [Difficulty.name], or `null` for all levels.
  final String? level;

  /// Whether to show only favourited routines.
  final bool favouritesOnly;

  /// Active sort order for the filtered list.
  final RoutineSortOrder sortOrder;

  /// Currently active library tab (`Presets` or `My routines`).
  final RoutineLibraryTab tab;

  /// Number of active sheet/chip filters (excluding search and tab).
  int get activeFilterCount {
    var count = 0;
    if (targetArea != null) count++;
    if (quickTimeFilter != null) count++;
    if (durationBucket != RoutineDurationBucket.all) count++;
    if (level != null) count++;
    if (favouritesOnly) count++;
    if (sortOrder != RoutineSortOrder.recommended) count++;
    return count;
  }

  /// Whether any search text or filter is active.
  bool get hasAnyFilter => searchQuery.trim().isNotEmpty || activeFilterCount > 0;

  /// Returns a copy with updated fields.
  RoutineLibraryFilterState copyWith({
    String? searchQuery,
    String? targetArea,
    bool clearTargetArea = false,
    RoutineQuickTimeFilter? quickTimeFilter,
    bool clearQuickTimeFilter = false,
    RoutineDurationBucket? durationBucket,
    String? level,
    bool clearLevel = false,
    bool? favouritesOnly,
    RoutineSortOrder? sortOrder,
    RoutineLibraryTab? tab,
  }) {
    return RoutineLibraryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      targetArea: clearTargetArea ? null : (targetArea ?? this.targetArea),
      quickTimeFilter: clearQuickTimeFilter
          ? null
          : (quickTimeFilter ?? this.quickTimeFilter),
      durationBucket: durationBucket ?? this.durationBucket,
      level: clearLevel ? null : (level ?? this.level),
      favouritesOnly: favouritesOnly ?? this.favouritesOnly,
      sortOrder: sortOrder ?? this.sortOrder,
      tab: tab ?? this.tab,
    );
  }
}

/// Pure filtering and sorting helper for [RoutineSummary] lists.
List<RoutineSummary> filterRoutines(
  List<RoutineSummary> all,
  RoutineLibraryFilterState filter,
  Set<String> favouriteIds, {
  String? recommendedRoutineId,
  Map<String, int> usageCounts = const {},
}) {
  const discovery = RoutineDiscoveryService();
  final q = filter.searchQuery.trim().toLowerCase();

  final filtered = all.where((summary) {
    final r = summary.routine;

    // Tab match
    if (filter.tab == RoutineLibraryTab.presets && !r.isPreset) {
      return false;
    }
    if (filter.tab == RoutineLibraryTab.myRoutines && r.isPreset) {
      return false;
    }

    // Area match
    if (filter.targetArea != null && r.targetArea != filter.targetArea) {
      return false;
    }

    // Level match
    if (filter.level != null && r.level != filter.level) {
      return false;
    }

    // Quick time chip match (inclusive <= 3/5/10 min)
    final secs = summary.totalDurationSeconds;
    if (!discovery.matchesQuickTime(secs, filter.quickTimeFilter)) {
      return false;
    }

    // Duration bucket match (boundaries: <300, 300..600 inclusive, >600)
    switch (filter.durationBucket) {
      case RoutineDurationBucket.all:
        break;
      case RoutineDurationBucket.under5Min:
        if (secs >= 300) return false;
      case RoutineDurationBucket.fiveTo10Min:
        if (secs < 300 || secs > 600) return false;
      case RoutineDurationBucket.over10Min:
        if (secs <= 600) return false;
    }

    // Favourites match
    if (filter.favouritesOnly && !favouriteIds.contains(r.id)) {
      return false;
    }

    // Search match (name, area key/label, description)
    if (q.isNotEmpty) {
      final nameMatch = r.name.toLowerCase().contains(q);
      final areaKeyMatch = r.targetArea.toLowerCase().contains(q);
      final areaLabelMatch =
          BodyArea.fromString(r.targetArea).label.toLowerCase().contains(q);
      final descMatch = (r.description ?? '').toLowerCase().contains(q);
      if (!nameMatch && !areaKeyMatch && !areaLabelMatch && !descMatch) {
        return false;
      }
    }

    return true;
  }).toList();

  return discovery.sortItems<RoutineSummary>(
    filtered,
    sort: filter.sortOrder,
    idOf: (s) => s.routine.id,
    nameOf: (s) => s.routine.name,
    durationOf: (s) => s.totalDurationSeconds,
    recommendedRoutineId: recommendedRoutineId,
    usageCounts: usageCounts,
  );
}

/// ViewModel managing search, filter chips, filter sheet, and active tab.
class RoutineLibraryFilterNotifier extends Notifier<RoutineLibraryFilterState> {
  @override
  RoutineLibraryFilterState build() => const RoutineLibraryFilterState();

  /// Updates the search text.
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  /// Sets the target area (`null` for All).
  void setTargetArea(String? area) {
    state = state.copyWith(targetArea: area, clearTargetArea: area == null);
  }

  /// Sets the quick time chip (`null` for no limit).
  void setQuickTime(RoutineQuickTimeFilter? filter) {
    state = state.copyWith(
      quickTimeFilter: filter,
      clearQuickTimeFilter: filter == null,
    );
  }

  /// Sets the active sort order.
  void setSortOrder(RoutineSortOrder sortOrder) {
    state = state.copyWith(sortOrder: sortOrder);
  }

  /// Sets the active tab (`Presets` or `My routines`).
  void setTab(RoutineLibraryTab tab) {
    state = state.copyWith(tab: tab);
  }

  /// Applies sheet filters in one update.
  void applySheetFilters({
    required RoutineDurationBucket durationBucket,
    required String? level,
    required bool favouritesOnly,
    RoutineSortOrder? sortOrder,
  }) {
    state = state.copyWith(
      durationBucket: durationBucket,
      level: level,
      clearLevel: level == null,
      favouritesOnly: favouritesOnly,
      sortOrder: sortOrder ?? state.sortOrder,
    );
  }

  /// Clears all search and filter selections while preserving the active tab.
  void clearAll() {
    state = RoutineLibraryFilterState(tab: state.tab);
  }
}

/// Provides [RoutineLibraryFilterNotifier].
final routineLibraryFilterProvider =
    NotifierProvider<RoutineLibraryFilterNotifier, RoutineLibraryFilterState>(
  RoutineLibraryFilterNotifier.new,
);

/// Streams all routines paired with computed duration, count, and thumbnail key.
final routineSummariesProvider = StreamProvider<List<RoutineSummary>>((ref) {
  return ref.watch(routineRepositoryProvider).watchAllWithStats();
});

/// Exposes the current set of favourited routine IDs for instant heart updates.
final favouriteIdsProvider = Provider<Set<String>>((ref) {
  final favs = ref.watch(favouritesProvider('routine')).asData?.value ?? const [];
  return favs.map((f) => f.targetId).toSet();
});

/// Provides the pure-Dart [RoutineDiscoveryService].
final routineDiscoveryServiceProvider = Provider<RoutineDiscoveryService>(
  (ref) => const RoutineDiscoveryService(),
);

/// Personalized "For you" routine recommendation derived from recent pain
/// entries and profile work type.
final forYouRoutineProvider =
    Provider<({RoutineSummary summary, String reason})?>((ref) {
  final summaries = ref.watch(routineSummariesProvider).asData?.value;
  if (summaries == null || summaries.isEmpty) return null;

  final painEntries = ref.watch(painEntriesProvider).asData?.value ?? const [];
  final profile = ref.watch(profileProvider).asData?.value;
  final recommender = ref.watch(recommendationServiceProvider);
  final now = ref.watch(clockProvider)();

  final records = painEntries
      .map(
        (e) => PainRecord(
          id: e.id,
          bodyArea: e.bodyArea,
          painLevel: e.painLevel,
          loggedAt: e.loggedAt,
        ),
      )
      .toList();

  final suggestion = recommender.suggest(
    recentPain: records,
    workType: profile?.workType,
    now: now,
    availableRoutineIds: summaries.map((s) => s.routine.id).toSet(),
  );

  for (final s in summaries) {
    if (s.routine.id == suggestion.routineId) {
      return (summary: s, reason: suggestion.reason);
    }
  }
  return (summary: summaries.first, reason: suggestion.reason);
});

/// Up to 5 most recently used distinct routines from session history.
final recentRoutinesProvider = Provider<List<RoutineSummary>>((ref) {
  final summaries = ref.watch(routineSummariesProvider).asData?.value;
  final sessions = ref.watch(sessionsProvider).asData?.value;
  if (summaries == null || sessions == null || sessions.isEmpty) {
    return const [];
  }

  final discovery = ref.watch(routineDiscoveryServiceProvider);
  final history = sessions
      .map(
        (s) => SessionHistoryItem(
          routineId: s.routineId,
          startedAt: s.startedAt,
          completedAt: s.completedAt,
        ),
      )
      .toList();

  final recentIds = discovery.recentRoutineIds(history, limit: 5);
  final byId = {for (final s in summaries) s.routine.id: s};
  return [
    for (final id in recentIds)
      if (byId[id] != null) byId[id]!,
  ];
});

/// Set of routine IDs completed on the current local calendar day.
final doneTodayRoutineIdsProvider = Provider<Set<String>>((ref) {
  final sessions = ref.watch(sessionsProvider).asData?.value;
  if (sessions == null || sessions.isEmpty) return const {};

  final discovery = ref.watch(routineDiscoveryServiceProvider);
  final now = ref.watch(clockProvider)();
  final history = sessions
      .map(
        (s) => SessionHistoryItem(
          routineId: s.routineId,
          startedAt: s.startedAt,
          completedAt: s.completedAt,
        ),
      )
      .toList();
  return discovery.doneTodayRoutineIds(history, now: now);
});

/// Combines [routineSummariesProvider], [favouriteIdsProvider], and
/// [routineLibraryFilterProvider] to produce filtered and sorted routines.
final filteredRoutinesProvider =
    Provider<AsyncValue<List<RoutineSummary>>>((ref) {
  final summariesAsync = ref.watch(routineSummariesProvider);
  final filter = ref.watch(routineLibraryFilterProvider);
  final favouriteIds = ref.watch(favouriteIdsProvider);
  final forYou = ref.watch(forYouRoutineProvider);
  final sessions = ref.watch(sessionsProvider).asData?.value ?? const [];
  final discovery = ref.watch(routineDiscoveryServiceProvider);

  final counts = discovery.usageCounts(
    sessions
        .map(
          (s) => SessionHistoryItem(
            routineId: s.routineId,
            startedAt: s.startedAt,
            completedAt: s.completedAt,
          ),
        )
        .toList(),
  );

  return summariesAsync.whenData(
    (all) => filterRoutines(
      all,
      filter,
      favouriteIds,
      recommendedRoutineId: forYou?.summary.routine.id,
      usageCounts: counts,
    ),
  );
});
