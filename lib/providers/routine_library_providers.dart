import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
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
    this.durationBucket = RoutineDurationBucket.all,
    this.level,
    this.favouritesOnly = false,
    this.tab = RoutineLibraryTab.presets,
  });

  /// Search text matching routine name, target area, or description.
  final String searchQuery;

  /// Selected [BodyArea.name], or `null` for all areas.
  final String? targetArea;

  /// Selected duration bucket.
  final RoutineDurationBucket durationBucket;

  /// Selected [Difficulty.name], or `null` for all levels.
  final String? level;

  /// Whether to show only favourited routines.
  final bool favouritesOnly;

  /// Currently active library tab (`Presets` or `My routines`).
  final RoutineLibraryTab tab;

  /// Number of active sheet/chip filters (excluding search and tab).
  int get activeFilterCount {
    var count = 0;
    if (targetArea != null) count++;
    if (durationBucket != RoutineDurationBucket.all) count++;
    if (level != null) count++;
    if (favouritesOnly) count++;
    return count;
  }

  /// Whether any search text or filter is active.
  bool get hasAnyFilter => searchQuery.trim().isNotEmpty || activeFilterCount > 0;

  /// Returns a copy with updated fields.
  RoutineLibraryFilterState copyWith({
    String? searchQuery,
    String? targetArea,
    bool clearTargetArea = false,
    RoutineDurationBucket? durationBucket,
    String? level,
    bool clearLevel = false,
    bool? favouritesOnly,
    RoutineLibraryTab? tab,
  }) {
    return RoutineLibraryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      targetArea: clearTargetArea ? null : (targetArea ?? this.targetArea),
      durationBucket: durationBucket ?? this.durationBucket,
      level: clearLevel ? null : (level ?? this.level),
      favouritesOnly: favouritesOnly ?? this.favouritesOnly,
      tab: tab ?? this.tab,
    );
  }
}

/// Pure filtering helper for [RoutineSummary] lists.
List<RoutineSummary> filterRoutines(
  List<RoutineSummary> all,
  RoutineLibraryFilterState filter,
  Set<String> favouriteIds,
) {
  final q = filter.searchQuery.trim().toLowerCase();

  return all.where((summary) {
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

    // Duration bucket match (boundaries: <300, 300..600 inclusive, >600)
    final secs = summary.totalDurationSeconds;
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

  /// Sets the active tab (`Presets` or `My routines`).
  void setTab(RoutineLibraryTab tab) {
    state = state.copyWith(tab: tab);
  }

  /// Applies sheet filters in one update.
  void applySheetFilters({
    required RoutineDurationBucket durationBucket,
    required String? level,
    required bool favouritesOnly,
  }) {
    state = state.copyWith(
      durationBucket: durationBucket,
      level: level,
      clearLevel: level == null,
      favouritesOnly: favouritesOnly,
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

/// Combines [routineSummariesProvider], [favouriteIdsProvider], and
/// [routineLibraryFilterProvider] to produce filtered routines.
final filteredRoutinesProvider =
    Provider<AsyncValue<List<RoutineSummary>>>((ref) {
  final summariesAsync = ref.watch(routineSummariesProvider);
  final filter = ref.watch(routineLibraryFilterProvider);
  final favouriteIds = ref.watch(favouriteIdsProvider);

  return summariesAsync.whenData(
    (all) => filterRoutines(all, filter, favouriteIds),
  );
});
