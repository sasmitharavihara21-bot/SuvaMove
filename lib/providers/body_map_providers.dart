import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/body_map_summary_service.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// UI state for the Body Map tab.
class BodyMapState {
  /// Creates a [BodyMapState].
  const BodyMapState({
    this.view = BodyView.front,
    this.selectedZone,
    this.showLabels = false,
  });

  /// Active front/back orientation.
  final BodyView view;

  /// Currently highlighted body zone, if any.
  final BodyMapZone? selectedZone;

  /// Whether zone name labels are shown next to markers on the body map.
  final bool showLabels;

  /// Returns a copy with updated fields.
  BodyMapState copyWith({
    BodyView? view,
    BodyMapZone? selectedZone,
    bool clearSelection = false,
    bool? showLabels,
  }) {
    return BodyMapState(
      view: view ?? this.view,
      selectedZone: clearSelection ? null : (selectedZone ?? this.selectedZone),
      showLabels: showLabels ?? this.showLabels,
    );
  }
}

/// ViewModel managing the Body Map orientation, selected zone, and label toggle.
class BodyMapViewModel extends Notifier<BodyMapState> {
  @override
  BodyMapState build() => const BodyMapState();

  /// Switches between [BodyView.front] and [BodyView.back].
  void setView(BodyView view) {
    state = state.copyWith(view: view);
  }

  /// Sets the currently selected [zone] without changing [BodyMapState.view].
  void selectZone(BodyMapZone? zone) {
    state = state.copyWith(selectedZone: zone, clearSelection: zone == null);
  }

  /// Selects [zone] and flips to the opposite view if [zone] is only visible there.
  void focusZone(BodyMapZone zone) {
    final onCurrent =
        BodyMapPaths.zonesFor(state.view).any((hit) => hit.zone == zone);
    if (onCurrent) {
      state = state.copyWith(selectedZone: zone);
      return;
    }
    final otherView =
        state.view == BodyView.front ? BodyView.back : BodyView.front;
    state = state.copyWith(view: otherView, selectedZone: zone);
  }

  /// Toggles whether zone name labels are displayed next to markers.
  void toggleLabels() {
    state = state.copyWith(showLabels: !state.showLabels);
  }

  /// Explicitly sets [BodyMapState.showLabels].
  void setShowLabels(bool show) {
    state = state.copyWith(showLabels: show);
  }
}

/// Provides [BodyMapViewModel].
final bodyMapViewModelProvider =
    NotifierProvider<BodyMapViewModel, BodyMapState>(BodyMapViewModel.new);

/// Provides the pure [BodyMapSummaryService].
final bodyMapSummaryServiceProvider = Provider<BodyMapSummaryService>(
  (_) => const BodyMapSummaryService(),
);

PainEntrySnapshot _toSnapshot(PainEntry entry) {
  return PainEntrySnapshot(
    id: entry.id,
    bodyArea: entry.bodyArea,
    side: entry.side,
    painLevel: entry.painLevel,
    painType: entry.painType,
    loggedAt: entry.loggedAt,
  );
}

/// Computes today's check-in summary for the "Today" card above the Body Map.
final bodyMapTodaySummaryProvider = Provider<TodayPainSummary>((ref) {
  final entries = ref.watch(painEntriesProvider).asData?.value ?? const [];
  final now = ref.watch(clockProvider)();
  final service = ref.watch(bodyMapSummaryServiceProvider);
  return service.summarizeToday(
    entries.map(_toSnapshot).toList(),
    now: now,
  );
});

/// Resolves up to 3 usual pain areas from the signed-in user's profile.
final bodyMapUsualAreasProvider = Provider<List<BodyArea>>((ref) {
  final profile = ref.watch(profileProvider).asData?.value;
  return ref
      .watch(bodyMapSummaryServiceProvider)
      .resolveUsualAreas(profile?.painAreasJson);
});

/// Computes the last 3 distinct logged zones for the "Recent areas" chips.
final bodyMapRecentZonesProvider = Provider<List<BodyMapZone>>((ref) {
  final entries = ref.watch(painEntriesProvider).asData?.value ?? const [];
  return ref
      .watch(bodyMapSummaryServiceProvider)
      .recentZones(entries.map(_toSnapshot).toList());
});

/// Computes the highest active pain zone (> 0) for the "Needs attention" chip.
final bodyMapNeedsAttentionProvider = Provider<NeedsAttentionZone?>((ref) {
  final latestMap =
      ref.watch(latestPainPerAreaProvider).asData?.value ?? const {};
  final snapshots = <String, PainEntrySnapshot>{
    for (final e in latestMap.entries) e.key: _toSnapshot(e.value),
  };
  return ref.watch(bodyMapSummaryServiceProvider).needsAttention(snapshots);
});

/// Computes [ZoneDetailSummary] for the currently selected [BodyMapZone], if any.
final selectedZoneDetailProvider = Provider<ZoneDetailSummary?>((ref) {
  final selected = ref.watch(bodyMapViewModelProvider).selectedZone;
  if (selected == null) return null;
  final latestMap =
      ref.watch(latestPainPerAreaProvider).asData?.value ?? const {};
  final snapshots = <String, PainEntrySnapshot>{
    for (final e in latestMap.entries) e.key: _toSnapshot(e.value),
  };
  final now = ref.watch(clockProvider)();
  return ref.watch(bodyMapSummaryServiceProvider).zoneDetail(
        zone: selected,
        latestByArea: snapshots,
        now: now,
      );
});

/// Outcome returned when quick-logging a zone via long-press.
class QuickLogOutcome {
  /// Creates a [QuickLogOutcome].
  const QuickLogOutcome({
    required this.entryId,
    required this.zone,
    required this.painLevel,
    required this.painType,
  });

  /// Created `PainEntry.id` (used for Undo).
  final String entryId;

  /// Zone that was logged.
  final BodyMapZone zone;

  /// Pain intensity (0–10) saved.
  final int painLevel;

  /// Pain sensation type saved.
  final String painType;
}

/// Command notifier for Body Map quick actions ("Nothing hurts today" and
/// long-press quick-log).
class BodyMapCommandNotifier extends AsyncNotifier<void> {
  final Map<String, Set<String>> _loggedTodayByDate = {};
  bool _nothingHurtsInFlight = false;

  @override
  FutureOr<void> build() {}

  String _dayKey(DateTime now) {
    final local = now.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  /// Logs a level-0 pain check-in for each of the user's usual pain areas
  /// (up to 3) that does not already have an entry today.
  ///
  /// Returns the number of newly created level-0 entries (`0` if already logged
  /// for today).
  Future<Result<int>> logNothingHurtsToday({
    List<BodyArea>? areasOverride,
  }) async {
    if (_nothingHurtsInFlight) return const Success(0);
    _nothingHurtsInFlight = true;
    state = const AsyncLoading();
    try {
      final now = ref.read(clockProvider)();
      final dayKey = _dayKey(now);
      final service = ref.read(bodyMapSummaryServiceProvider);
      final List<BodyArea> usualAreas =
          areasOverride ?? ref.read(bodyMapUsualAreasProvider);
      final existingEntries =
          (ref.read(painEntriesProvider).asData?.value ?? const [])
              .map(_toSnapshot)
              .toList();

      final recordedAreas = _loggedTodayByDate.putIfAbsent(dayKey, () => {});
      final candidates = service
          .areasMissingTodayCheckIn(
            usualAreas: usualAreas,
            entries: existingEntries,
            now: now,
          )
          .where((area) => !recordedAreas.contains(area.name))
          .toList();

      if (candidates.isEmpty) {
        state = const AsyncData(null);
        return const Success(0);
      }

      final repo = ref.read(painRepositoryProvider);
      var createdCount = 0;
      AppFailure? firstFailure;

      for (final area in candidates) {
        final res = await repo.create(
          bodyArea: area.name,
          side: BodySide.both.name,
          painLevel: 0,
          painType: PainType.stiff.name,
          loggedAt: now,
        );
        res.fold(
          onSuccess: (_) {
            recordedAreas.add(area.name);
            createdCount++;
          },
          onFailure: (failure) {
            firstFailure ??= failure;
          },
        );
      }

      if (firstFailure != null && createdCount == 0) {
        state = AsyncError(firstFailure!, StackTrace.current);
        return Failure(firstFailure!);
      }

      state = const AsyncData(null);
      return Success(createdCount);
    } finally {
      _nothingHurtsInFlight = false;
    }
  }

  /// Quick-logs [zone] in one tap/long-press using its latest pain level,
  /// sensation type, and side (or sensible defaults when never logged).
  Future<Result<QuickLogOutcome>> quickLogZone(BodyMapZone zone) async {
    state = const AsyncLoading();
    final now = ref.read(clockProvider)();
    final latestMap =
        ref.read(latestPainPerAreaProvider).asData?.value ?? const {};
    final last = latestMap[zone.libraryArea.name];

    final level = last?.painLevel ?? 3;
    final painType = last?.painType ?? PainType.stiff.name;
    final side = last?.side ?? BodySide.both.name;

    final res = await ref.read(painRepositoryProvider).create(
          bodyArea: zone.libraryArea.name,
          side: side,
          painLevel: level,
          painType: painType,
          loggedAt: now,
        );

    return res.fold(
      onSuccess: (entryId) {
        ref.read(bodyMapViewModelProvider.notifier).focusZone(zone);
        state = const AsyncData(null);
        return Success(
          QuickLogOutcome(
            entryId: entryId,
            zone: zone,
            painLevel: level,
            painType: painType,
          ),
        );
      },
      onFailure: (failure) {
        state = AsyncError(failure, StackTrace.current);
        return Failure(failure);
      },
    );
  }
}

/// Provides [BodyMapCommandNotifier].
final bodyMapCommandProvider =
    AsyncNotifierProvider<BodyMapCommandNotifier, void>(
  BodyMapCommandNotifier.new,
);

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
    this.triggerTag,
    this.dateFilter = PainHistoryDateFilter.all,
    this.customRange,
    this.sort = PainHistorySort.newest,
  });

  /// Free-text search matching notes or body area names.
  final String searchQuery;

  /// Selected body area key, or `null` for all areas.
  final String? bodyArea;

  /// Selected [PainTrigger.key], or `null` for all tags.
  final String? triggerTag;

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
      triggerTag != null ||
      dateFilter != PainHistoryDateFilter.all;

  /// Returns a copy with updated fields.
  PainHistoryFilterState copyWith({
    String? searchQuery,
    String? bodyArea,
    bool clearArea = false,
    String? triggerTag,
    bool clearTrigger = false,
    PainHistoryDateFilter? dateFilter,
    DateTimeRange? customRange,
    bool clearCustomRange = false,
    PainHistorySort? sort,
  }) {
    return PainHistoryFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      bodyArea: clearArea ? null : (bodyArea ?? this.bodyArea),
      triggerTag: clearTrigger ? null : (triggerTag ?? this.triggerTag),
      dateFilter: dateFilter ?? this.dateFilter,
      customRange:
          clearCustomRange ? null : (customRange ?? this.customRange),
      sort: sort ?? this.sort,
    );
  }
}

/// ViewModel managing Pain History search, area/date/tag filters, and sort order.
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

  /// Sets the trigger tag filter (`null` clears it).
  void setTriggerTag(String? tag) {
    state = state.copyWith(triggerTag: tag, clearTrigger: tag == null);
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

      if (filter.triggerTag != null) {
        final tags = PainTrigger.decodeJsonList(entry.triggersJson);
        if (!tags.contains(filter.triggerTag)) {
          return false;
        }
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
