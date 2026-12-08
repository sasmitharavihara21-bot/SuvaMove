import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// UI state for the Body Map tab.
class BodyMapState {
  /// Creates a [BodyMapState].
  const BodyMapState({
    this.view = BodyView.front,
    this.selectedZone,
  });

  /// Active front/back orientation.
  final BodyView view;

  /// Currently highlighted body zone, if any.
  final BodyMapZone? selectedZone;

  /// Returns a copy with updated fields.
  BodyMapState copyWith({
    BodyView? view,
    BodyMapZone? selectedZone,
    bool clearSelection = false,
  }) {
    return BodyMapState(
      view: view ?? this.view,
      selectedZone: clearSelection ? null : (selectedZone ?? this.selectedZone),
    );
  }
}

/// ViewModel managing the Body Map front/back orientation and selected zone.
class BodyMapViewModel extends Notifier<BodyMapState> {
  @override
  BodyMapState build() => const BodyMapState();

  /// Switches between [BodyView.front] and [BodyView.back].
  void setView(BodyView view) {
    state = state.copyWith(view: view);
  }

  /// Sets the currently selected [zone].
  void selectZone(BodyMapZone? zone) {
    state = state.copyWith(selectedZone: zone, clearSelection: zone == null);
  }
}

/// Provides [BodyMapViewModel].
final bodyMapViewModelProvider =
    NotifierProvider<BodyMapViewModel, BodyMapState>(BodyMapViewModel.new);

/// Overridable [SharedPreferences] loader for safety banner dismissal.
final sharedPrefsLoaderProvider = Provider<Future<SharedPreferences> Function()>(
  (_) => SharedPreferences.getInstance,
);

/// Tracks whether the safety advisory banner has been dismissed for today.
class SafetyDismissalNotifier extends AsyncNotifier<bool> {
  static const String _prefKey = 'safety_banner_dismissed_date';

  String _todayKey(DateTime now) {
    final local = now.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  @override
  Future<bool> build() async {
    final prefs = await ref.watch(sharedPrefsLoaderProvider)();
    final stored = prefs.getString(_prefKey);
    final today = _todayKey(ref.read(clockProvider)());
    return stored == today;
  }

  /// Dismisses the safety advisory banner for the rest of today.
  Future<void> dismissForToday() async {
    state = const AsyncData(true);
    final prefs = await ref.read(sharedPrefsLoaderProvider)();
    final today = _todayKey(ref.read(clockProvider)());
    await prefs.setString(_prefKey, today);
  }
}

/// Provides today's safety banner dismissal state.
final safetyDismissedProvider =
    AsyncNotifierProvider<SafetyDismissalNotifier, bool>(
  SafetyDismissalNotifier.new,
);

/// Sort order for [PainHistoryScreen].
enum PainHistorySort {
  newest('Newest'),
  oldest('Oldest'),
  highestPain('Highest pain');

  const PainHistorySort(this.label);

  /// Display label.
  final String label;
}

/// Quick date filter options for [PainHistoryScreen].
enum PainHistoryDateFilter {
  all('All'),
  today('Today'),
  last7Days('7 days'),
  last30Days('30 days'),
  custom('Custom');

  const PainHistoryDateFilter(this.label);

  /// Display label.
  final String label;
}

/// Filter and sort state for Pain History.
class PainHistoryFilterState {
  /// Creates a [PainHistoryFilterState].
  const PainHistoryFilterState({
    this.searchQuery = '',
    this.bodyArea,
    this.dateFilter = PainHistoryDateFilter.all,
    this.customRange,
    this.sort = PainHistorySort.newest,
  });

  /// Free-text search matching notes or body area names.
  final String searchQuery;

  /// Selected body area key, or `null` for all areas.
  final String? bodyArea;

  /// Active date preset.
  final PainHistoryDateFilter dateFilter;

  /// Custom date range when [dateFilter] is [PainHistoryDateFilter.custom].
  final DateTimeRange? customRange;

  /// Active sort order.
  final PainHistorySort sort;

  /// Whether any non-default filter is active.
  bool get hasActiveFilters =>
      searchQuery.trim().isNotEmpty ||
      bodyArea != null ||
      dateFilter != PainHistoryDateFilter.all;

  /// Returns a copy with updated fields.
  PainHistoryFilterState copyWith({
    String? searchQuery,
    String? bodyArea,
    bool clearArea = false,
    PainHistoryDateFilter? dateFilter,
    DateTimeRange? customRange,
    bool clearCustomRange = false,
    PainHistorySort? sort,
  }) {
    return PainHistoryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      bodyArea: clearArea ? null : (bodyArea ?? this.bodyArea),
      dateFilter: dateFilter ?? this.dateFilter,
      customRange:
          clearCustomRange ? null : (customRange ?? this.customRange),
      sort: sort ?? this.sort,
    );
  }
}

/// ViewModel managing Pain History search, area/date filters, and sort order.
class PainHistoryFilterNotifier extends Notifier<PainHistoryFilterState> {
  @override
  PainHistoryFilterState build() => const PainHistoryFilterState();

  /// Updates the search query.
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  /// Sets the body area filter (`null` clears it).
  void setBodyArea(String? area) {
    state = state.copyWith(bodyArea: area, clearArea: area == null);
  }

  /// Sets the date filter preset.
  void setDateFilter(PainHistoryDateFilter filter) {
    state = state.copyWith(
      dateFilter: filter,
      clearCustomRange: filter != PainHistoryDateFilter.custom,
    );
  }

  /// Sets a custom date range and activates [PainHistoryDateFilter.custom].
  void setCustomRange(DateTimeRange range) {
    state = state.copyWith(
      dateFilter: PainHistoryDateFilter.custom,
      customRange: range,
    );
  }

  /// Updates the sort order.
  void setSort(PainHistorySort sort) {
    state = state.copyWith(sort: sort);
  }

  /// Resets all filters while keeping sort.
  void clearFilters() {
    state = PainHistoryFilterState(sort: state.sort);
  }
}

/// Provides [PainHistoryFilterNotifier].
final painHistoryFilterProvider =
    NotifierProvider<PainHistoryFilterNotifier, PainHistoryFilterState>(
  PainHistoryFilterNotifier.new,
);

/// Derives filtered and sorted pain entries for Pain History.
final filteredPainHistoryProvider = Provider<AsyncValue<List<PainEntry>>>((ref) {
  final entriesAsync = ref.watch(painEntriesProvider);
  final filter = ref.watch(painHistoryFilterProvider);
  final now = ref.watch(clockProvider)().toLocal();

  return entriesAsync.whenData((entries) {
    final query = filter.searchQuery.trim().toLowerCase();

    final filtered = entries.where((entry) {
      if (filter.bodyArea != null && entry.bodyArea != filter.bodyArea) {
        return false;
      }

      if (query.isNotEmpty) {
        final areaLabel = BodyArea.fromString(entry.bodyArea).label.toLowerCase();
        final note = (entry.note ?? '').toLowerCase();
        final matchesArea =
            areaLabel.contains(query) || entry.bodyArea.toLowerCase().contains(query);
        final matchesNote = note.contains(query);
        if (!matchesArea && !matchesNote) {
          return false;
        }
      }

      final localLogged = entry.loggedAt.toLocal();
      switch (filter.dateFilter) {
        case PainHistoryDateFilter.all:
          break;
        case PainHistoryDateFilter.today:
          final startOfToday = DateTime(now.year, now.month, now.day);
          if (localLogged.isBefore(startOfToday)) return false;
        case PainHistoryDateFilter.last7Days:
          final cutoff = now.subtract(const Duration(days: 7));
          if (localLogged.isBefore(cutoff)) return false;
        case PainHistoryDateFilter.last30Days:
          final cutoff = now.subtract(const Duration(days: 30));
          if (localLogged.isBefore(cutoff)) return false;
        case PainHistoryDateFilter.custom:
          final range = filter.customRange;
          if (range != null) {
            final start = DateTime(
              range.start.year,
              range.start.month,
              range.start.day,
            );
            final end = DateTime(
              range.end.year,
              range.end.month,
              range.end.day,
              23,
              59,
              59,
            );
            if (localLogged.isBefore(start) || localLogged.isAfter(end)) {
              return false;
            }
          }
      }

      return true;
    }).toList();

    switch (filter.sort) {
      case PainHistorySort.newest:
        filtered.sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
      case PainHistorySort.oldest:
        filtered.sort((a, b) => a.loggedAt.compareTo(b.loggedAt));
      case PainHistorySort.highestPain:
        filtered.sort((a, b) {
          final cmp = b.painLevel.compareTo(a.painLevel);
          return cmp != 0 ? cmp : b.loggedAt.compareTo(a.loggedAt);
        });
    }

    return filtered;
  });
});
