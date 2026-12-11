import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';
import 'package:suvamove/domain/services/recommendation_service.dart';
import 'package:suvamove/domain/services/safety_service.dart';
import 'package:suvamove/domain/services/session_impact_service.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Filter criteria for the pain entries stream.
class PainFilter {
  /// Creates a [PainFilter].
  const PainFilter({this.bodyArea, this.from, this.to});

  /// Optional body area filter.
  final String? bodyArea;

  /// Optional inclusive start timestamp.
  final DateTime? from;

  /// Optional inclusive end timestamp.
  final DateTime? to;
}

/// Notifier holding [PainFilter] state.
class PainFilterNotifier extends Notifier<PainFilter> {
  @override
  PainFilter build() => const PainFilter();

  /// Updates the active pain filter.
  void setFilter(PainFilter filter) => state = filter;
}

/// Provides the active [PainFilter].
final painFilterProvider = NotifierProvider<PainFilterNotifier, PainFilter>(
  PainFilterNotifier.new,
);

/// Streams pain entries filtered by [painFilterProvider].
final painEntriesProvider = StreamProvider<List<PainEntry>>((ref) {
  final filter = ref.watch(painFilterProvider);
  final repo = ref.watch(painRepositoryProvider);
  return repo.watchAll().map((entries) {
    return entries.where((e) {
      if (filter.bodyArea != null &&
          filter.bodyArea!.isNotEmpty &&
          e.bodyArea != filter.bodyArea) {
        return false;
      }
      if (filter.from != null && e.loggedAt.isBefore(filter.from!)) {
        return false;
      }
      if (filter.to != null && e.loggedAt.isAfter(filter.to!)) {
        return false;
      }
      return true;
    }).toList();
  });
});

/// Streams the latest pain entry per body area.
final latestPainPerAreaProvider = StreamProvider<Map<String, PainEntry>>((ref) {
  return ref.watch(painRepositoryProvider).watchLatestPerArea();
});

/// Filter criteria for the routine library stream.
class RoutineFilter {
  /// Creates a [RoutineFilter].
  const RoutineFilter({
    this.query,
    this.targetArea,
    this.maxDurationSeconds,
  });

  /// Optional search query.
  final String? query;

  /// Optional target body area.
  final String? targetArea;

  /// Optional maximum routine duration in seconds.
  final int? maxDurationSeconds;
}

/// Notifier holding [RoutineFilter] state.
class RoutineFilterNotifier extends Notifier<RoutineFilter> {
  @override
  RoutineFilter build() => const RoutineFilter();

  /// Updates the active routine filter.
  void setFilter(RoutineFilter filter) => state = filter;
}

/// Provides the active [RoutineFilter].
final routineFilterProvider =
    NotifierProvider<RoutineFilterNotifier, RoutineFilter>(
  RoutineFilterNotifier.new,
);

/// Streams combined preset and user routines filtered by [routineFilterProvider].
final routineLibraryProvider = StreamProvider<List<Routine>>((ref) {
  final filter = ref.watch(routineFilterProvider);
  return ref.watch(routineRepositoryProvider).watchAll(
        query: filter.query,
        targetArea: filter.targetArea,
        maxDurationSeconds: filter.maxDurationSeconds,
      );
});

/// Streams a single [RoutineDetail] by routine ID.
final routineDetailProvider =
    StreamProvider.family<RoutineDetail?, String>((ref, routineId) {
  return ref.watch(routineRepositoryProvider).watchById(routineId);
});

/// Streams all non-deleted break schedules.
final breaksProvider = StreamProvider<List<BreakSchedule>>((ref) {
  return ref.watch(breakRepositoryProvider).watchAll();
});

/// Streams recent non-deleted session logs.
final sessionsProvider = StreamProvider<List<SessionLog>>((ref) {
  return ref.watch(sessionRepositoryProvider).watchRecent(limit: 100);
});

/// Streams favourites filtered by target type (`exercise` or `routine`).
final favouritesProvider =
    StreamProvider.family<List<Favourite>, String>((ref, targetType) {
  return ref.watch(favouriteRepositoryProvider).watchByType(targetType);
});

/// Streams the signed-in user's [UserProfile] via [ProfileRepository].
final profileProvider = StreamProvider<UserProfile?>((ref) {
  return ref.watch(profileRepositoryProvider).watch();
});

/// Computes [PainTrendSummary] for `({String area, int periodDays})`.
final trendProvider = Provider.family<PainTrendSummary, ({String area, int periodDays})>(
  (ref, args) {
    final entries = ref.watch(painEntriesProvider).asData?.value ?? const [];
    final records = entries
        .map(
          (e) => PainRecord(
            id: e.id,
            bodyArea: e.bodyArea,
            painLevel: e.painLevel,
            loggedAt: e.loggedAt,
          ),
        )
        .toList();
    return ref.watch(painTrendServiceProvider).analyze(
          records,
          bodyArea: args.area,
          periodDays: args.periodDays,
          now: ref.watch(clockProvider)(),
        );
  },
);

/// Computes [SessionStats] from recent sessions.
final sessionStatsProvider = Provider<SessionStats>((ref) {
  final sessions = ref.watch(sessionsProvider).asData?.value ?? const [];
  final records = sessions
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
  return ref.watch(sessionImpactServiceProvider).analyze(
        records,
        now: ref.watch(clockProvider)(),
      );
});

/// Optional manual body-area override for the Body Map's Suggested Routine
/// card (`null` means auto-suggest based on highest recent pain).
class SelectedSuggestionAreaNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  /// Selects a [BodyArea.name] manually, or `null` for Auto.
  void selectArea(String? area) => state = area;
}

/// Provides [SelectedSuggestionAreaNotifier].
final selectedSuggestionAreaProvider =
    NotifierProvider<SelectedSuggestionAreaNotifier, String?>(
  SelectedSuggestionAreaNotifier.new,
);

/// Computes the home screen [RoutineSuggestion] from recent pain and profile,
/// or from [selectedSuggestionAreaProvider] when manually chosen.
final homeSuggestionProvider = Provider<RoutineSuggestion>((ref) {
  final selectedArea = ref.watch(selectedSuggestionAreaProvider);
  final latestMap =
      ref.watch(latestPainPerAreaProvider).asData?.value ?? const {};
  final profile = ref.watch(profileProvider).asData?.value;
  final routines = ref.watch(routineLibraryProvider).asData?.value;
  final availableIds = routines?.map((r) => r.id).toSet();

  if (selectedArea != null) {
    return ref.watch(recommendationServiceProvider).suggestForArea(
          selectedArea,
          availableRoutineIds: availableIds,
        );
  }

  final recentRecords = latestMap.values
      .map(
        (e) => PainRecord(
          id: e.id,
          bodyArea: e.bodyArea,
          painLevel: e.painLevel,
          loggedAt: e.loggedAt,
        ),
      )
      .toList();

  return ref.watch(recommendationServiceProvider).suggest(
        recentPain: recentRecords,
        workType: profile?.workType,
        now: ref.watch(clockProvider)(),
        availableRoutineIds: availableIds,
      );
});

/// Evaluates recent pain entries for a non-diagnostic [SafetyAdvisory].
final safetyAdvisoryProvider = Provider<SafetyAdvisory?>((ref) {
  final entries = ref.watch(painEntriesProvider).asData?.value ?? const [];
  final records = entries
      .map(
        (e) => PainRecord(
          id: e.id,
          bodyArea: e.bodyArea,
          painLevel: e.painLevel,
          loggedAt: e.loggedAt,
        ),
      )
      .toList();
  return ref.watch(safetyServiceProvider).evaluate(
        records,
        now: ref.watch(clockProvider)(),
      );
});

/// Command notifier for pain entry CRUD operations.
class PainCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Creates a pain entry.
  Future<Result<String>> create({
    required String bodyArea,
    required String side,
    required int painLevel,
    required String painType,
    String? note,
    List<String> triggers = const [],
    DateTime? loggedAt,
  }) =>
      _run(
        () {
          final repo = ref.read(painRepositoryProvider);
          if (triggers.isEmpty) {
            return repo.create(
              bodyArea: bodyArea,
              side: side,
              painLevel: painLevel,
              painType: painType,
              note: note,
              loggedAt: loggedAt,
            );
          }
          return repo.create(
            bodyArea: bodyArea,
            side: side,
            painLevel: painLevel,
            painType: painType,
            note: note,
            triggers: triggers,
            loggedAt: loggedAt,
          );
        },
      );

  /// Updates an existing pain entry.
  Future<Result<void>> updateEntry({
    required String id,
    required String bodyArea,
    required String side,
    required int painLevel,
    required String painType,
    String? note,
    List<String> triggers = const [],
    DateTime? loggedAt,
  }) =>
      _run(
        () {
          final repo = ref.read(painRepositoryProvider);
          if (triggers.isEmpty) {
            return repo.update(
              id: id,
              bodyArea: bodyArea,
              side: side,
              painLevel: painLevel,
              painType: painType,
              note: note,
              loggedAt: loggedAt,
            );
          }
          return repo.update(
            id: id,
            bodyArea: bodyArea,
            side: side,
            painLevel: painLevel,
            painType: painType,
            note: note,
            triggers: triggers,
            loggedAt: loggedAt,
          );
        },
      );

  /// Soft-deletes a pain entry.
  Future<Result<void>> deleteEntry(String id) =>
      _run(() => ref.read(painRepositoryProvider).softDelete(id));

  /// Restores a soft-deleted pain entry.
  Future<Result<void>> restoreEntry(String id) =>
      _run(() => ref.read(painRepositoryProvider).restore(id));

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = const AsyncLoading();
    final res = await action();
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [PainCommandNotifier].
final painCommandProvider = AsyncNotifierProvider<PainCommandNotifier, void>(
  PainCommandNotifier.new,
);

/// Command notifier for user routine CRUD and preset duplication.
class RoutineCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Creates a user routine.
  Future<Result<String>> create({
    required String name,
    required String targetArea,
    required String level,
    String? description,
    required List<RoutineItemInput> items,
  }) =>
      _run(
        () => ref.read(routineRepositoryProvider).create(
              name: name,
              targetArea: targetArea,
              level: level,
              description: description,
              items: items,
            ),
      );

  /// Updates a user routine.
  Future<Result<void>> updateRoutine({
    required String id,
    required String name,
    required String targetArea,
    required String level,
    String? description,
    required List<RoutineItemInput> items,
  }) =>
      _run(
        () => ref.read(routineRepositoryProvider).update(
              id: id,
              name: name,
              targetArea: targetArea,
              level: level,
              description: description,
              items: items,
            ),
      );

  /// Soft-deletes a user routine.
  Future<Result<void>> deleteRoutine(String id) =>
      _run(() => ref.read(routineRepositoryProvider).softDelete(id));

  /// Restores a soft-deleted user routine.
  Future<Result<void>> restoreRoutine(String id) =>
      _run(() => ref.read(routineRepositoryProvider).restore(id));

  /// Duplicates a preset routine into a user-owned routine.
  Future<Result<String>> duplicatePreset(String presetId) =>
      _run(() => ref.read(routineRepositoryProvider).duplicatePreset(presetId));

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = const AsyncLoading();
    final res = await action();
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [RoutineCommandNotifier].
final routineCommandProvider =
    AsyncNotifierProvider<RoutineCommandNotifier, void>(
  RoutineCommandNotifier.new,
);

/// Command notifier for break schedule CRUD operations.
class BreakCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Creates a break schedule.
  Future<Result<String>> create({
    required String label,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
    String? routineId,
    bool enabled = true,
  }) =>
      _run(
        () => ref.read(breakRepositoryProvider).create(
              label: label,
              intervalMinutes: intervalMinutes,
              startMinuteOfDay: startMinuteOfDay,
              endMinuteOfDay: endMinuteOfDay,
              daysMask: daysMask,
              routineId: routineId,
              enabled: enabled,
            ),
      );

  /// Updates a break schedule.
  Future<Result<void>> updateSchedule({
    required String id,
    required String label,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
    String? routineId,
    bool enabled = true,
  }) =>
      _run(
        () => ref.read(breakRepositoryProvider).update(
              id: id,
              label: label,
              intervalMinutes: intervalMinutes,
              startMinuteOfDay: startMinuteOfDay,
              endMinuteOfDay: endMinuteOfDay,
              daysMask: daysMask,
              routineId: routineId,
              enabled: enabled,
            ),
      );

  /// Toggles a break schedule's enabled state and reschedules notifications.
  Future<Result<void>> setEnabled(String id, bool enabled) =>
      _run(() => ref.read(breakRepositoryProvider).setEnabled(id, enabled));

  /// Soft-deletes a break schedule.
  Future<Result<void>> deleteSchedule(String id) =>
      _run(() => ref.read(breakRepositoryProvider).softDelete(id));

  /// Soft-deletes a break schedule and reschedules notifications.
  Future<Result<void>> softDelete(String id) => deleteSchedule(id);

  /// Restores a soft-deleted break schedule and reschedules notifications.
  Future<Result<void>> restore(String id) =>
      _run(() => ref.read(breakRepositoryProvider).restore(id));

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = const AsyncLoading();
    final res = await action();
    await res.fold(
      onSuccess: (_) async {
        await ref.read(breakReminderServiceProvider).reschedule();
        state = const AsyncData(null);
      },
      onFailure: (f) async {
        state = AsyncError(f, StackTrace.current);
      },
    );
    return res;
  }
}

/// Provides [BreakCommandNotifier].
final breakCommandProvider = AsyncNotifierProvider<BreakCommandNotifier, void>(
  BreakCommandNotifier.new,
);

/// Command notifier for guided session lifecycle operations.
class SessionCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Starts a session.
  Future<Result<SessionLog>> start({
    String? routineId,
    required String bodyArea,
    required int painBefore,
    required int exercisesTotal,
  }) =>
      _run(
        () => ref.read(sessionRepositoryProvider).startSession(
              routineId: routineId,
              bodyArea: bodyArea,
              painBefore: painBefore,
              exercisesTotal: exercisesTotal,
            ),
      );

  /// Completes a session.
  Future<Result<SessionLog>> complete({
    required String sessionId,
    required int painAfter,
    required int exercisesCompleted,
  }) =>
      _run(
        () => ref.read(sessionRepositoryProvider).completeSession(
              sessionId: sessionId,
              painAfter: painAfter,
              exercisesCompleted: exercisesCompleted,
            ),
      );

  /// Cancels a session.
  Future<Result<SessionLog>> cancel({
    required String sessionId,
    required int exercisesCompleted,
  }) =>
      _run(
        () => ref.read(sessionRepositoryProvider).cancelSession(
              sessionId: sessionId,
              exercisesCompleted: exercisesCompleted,
            ),
      );

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = const AsyncLoading();
    final res = await action();
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [SessionCommandNotifier].
final sessionCommandProvider =
    AsyncNotifierProvider<SessionCommandNotifier, void>(
  SessionCommandNotifier.new,
);

/// Command notifier for toggling favourites.
class FavouriteCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Toggles a favourite item.
  Future<Result<bool>> toggle({
    required String targetId,
    required String targetType,
  }) async {
    state = const AsyncLoading();
    final res = await ref.read(favouriteRepositoryProvider).toggle(
          targetId: targetId,
          targetType: targetType,
        );
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [FavouriteCommandNotifier].
final favouriteCommandProvider =
    AsyncNotifierProvider<FavouriteCommandNotifier, void>(
  FavouriteCommandNotifier.new,
);

/// Command notifier for profile updates.
class ProfileCommandNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Updates user profile preferences.
  Future<Result<void>> updateProfile({
    required String displayName,
    required String workType,
    required List<String> painAreas,
    required String darkModePref,
    required bool remindersEnabled,
  }) async {
    state = const AsyncLoading();
    final res = await ref.read(profileRepositoryProvider).update(
          displayName: displayName,
          workType: workType,
          painAreas: painAreas,
          darkModePref: darkModePref,
          remindersEnabled: remindersEnabled,
        );
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [ProfileCommandNotifier].
final profileCommandProvider =
    AsyncNotifierProvider<ProfileCommandNotifier, void>(
  ProfileCommandNotifier.new,
);
