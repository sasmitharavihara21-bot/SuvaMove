import 'package:suvamove/domain/models/body_enums.dart';

/// Quick duration chip filter at the top of the Routines tab.
enum RoutineQuickTimeFilter {
  /// Routines with total duration <= 3 minutes (180 seconds).
  threeMin('3 min', 180),

  /// Routines with total duration <= 5 minutes (300 seconds).
  fiveMin('5 min', 300),

  /// Routines with total duration <= 10 minutes (600 seconds).
  tenMin('10 min', 600);

  const RoutineQuickTimeFilter(this.label, this.maxSeconds);

  /// Human-readable chip label.
  final String label;

  /// Inclusive maximum duration in seconds.
  final int maxSeconds;
}

/// Sort order for the routine library list.
enum RoutineSortOrder {
  /// Recommended routine first, then alphabetical.
  recommended('Recommended'),

  /// Shortest total duration first, then alphabetical.
  shortest('Shortest'),

  /// Highest session count first, then alphabetical.
  mostUsed('Most used'),

  /// Alphabetical by routine name.
  aToZ('A–Z');

  const RoutineSortOrder(this.label);

  /// Human-readable label shown in the sort selector.
  final String label;
}

/// Lightweight session snapshot used by [RoutineDiscoveryService] without
/// importing Drift table classes into the pure-Dart domain layer.
class SessionHistoryItem {
  /// Creates a [SessionHistoryItem].
  const SessionHistoryItem({
    required this.routineId,
    required this.startedAt,
    this.completedAt,
  });

  /// Associated routine ID, or `null` for ad-hoc quick resets.
  final String? routineId;

  /// Timestamp when the session began.
  final DateTime startedAt;

  /// Timestamp when the session completed, or `null` if incomplete.
  final DateTime? completedAt;
}

/// Pure-Dart discovery, ranking, tagging, and duration-scaling helpers for the
/// Routines tab and Routine Detail screen.
class RoutineDiscoveryService {
  /// Creates a [RoutineDiscoveryService].
  const RoutineDiscoveryService();

  /// Minimum duration in seconds enforced for every scaled step.
  static const int minScaledStepSeconds = 5;

  /// Maximum duration in seconds allowed for a scaled step.
  static const int maxScaledStepSeconds = 600;

  /// Returns whether [totalSeconds] fits within [filter].
  ///
  /// When [filter] is `null`, every duration matches.
  bool matchesQuickTime(
    int totalSeconds,
    RoutineQuickTimeFilter? filter,
  ) {
    if (filter == null) return true;
    return totalSeconds <= filter.maxSeconds;
  }

  /// Returns up to [limit] distinct routine IDs ordered by most recent
  /// session timestamp (preferring `completedAt`, falling back to `startedAt`).
  List<String> recentRoutineIds(
    List<SessionHistoryItem> sessions, {
    int limit = 5,
  }) {
    if (limit <= 0 || sessions.isEmpty) return const [];
    final sorted = [...sessions]
      ..sort((a, b) {
        final aTime = a.completedAt ?? a.startedAt;
        final bTime = b.completedAt ?? b.startedAt;
        return bTime.compareTo(aTime);
      });
    final seen = <String>{};
    final result = <String>[];
    for (final s in sorted) {
      final id = s.routineId;
      if (id == null || id.isEmpty) continue;
      if (seen.add(id)) {
        result.add(id);
        if (result.length >= limit) break;
      }
    }
    return result;
  }

  /// Returns the set of routine IDs completed on the same local calendar day
  /// as [now].
  Set<String> doneTodayRoutineIds(
    List<SessionHistoryItem> sessions, {
    required DateTime now,
  }) {
    final localNow = now.toLocal();
    final ids = <String>{};
    for (final s in sessions) {
      final id = s.routineId;
      final completed = s.completedAt;
      if (id == null || id.isEmpty || completed == null) continue;
      final localDone = completed.toLocal();
      if (localDone.year == localNow.year &&
          localDone.month == localNow.month &&
          localDone.day == localNow.day) {
        ids.add(id);
      }
    }
    return ids;
  }

  /// Counts sessions per routine ID.
  Map<String, int> usageCounts(List<SessionHistoryItem> sessions) {
    final counts = <String, int>{};
    for (final s in sessions) {
      final id = s.routineId;
      if (id == null || id.isEmpty) continue;
      counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  }

  /// Returns a sorted copy of [items] according to [sort].
  List<T> sortItems<T>(
    List<T> items, {
    required RoutineSortOrder sort,
    required String Function(T) idOf,
    required String Function(T) nameOf,
    required int Function(T) durationOf,
    String? recommendedRoutineId,
    Map<String, int> usageCounts = const {},
  }) {
    if (sort == RoutineSortOrder.recommended) {
      if (recommendedRoutineId == null) return [...items];
      return [
        for (final item in items)
          if (idOf(item) == recommendedRoutineId) item,
        for (final item in items)
          if (idOf(item) != recommendedRoutineId) item,
      ];
    }

    final copy = [...items];
    copy.sort((a, b) {
      final aName = nameOf(a).toLowerCase();
      final bName = nameOf(b).toLowerCase();
      switch (sort) {
        case RoutineSortOrder.recommended:
          return 0;
        case RoutineSortOrder.shortest:
          final cmp = durationOf(a).compareTo(durationOf(b));
          if (cmp != 0) return cmp;
          return aName.compareTo(bName);
        case RoutineSortOrder.mostUsed:
          final aCount = usageCounts[idOf(a)] ?? 0;
          final bCount = usageCounts[idOf(b)] ?? 0;
          final cmp = bCount.compareTo(aCount);
          if (cmp != 0) return cmp;
          return aName.compareTo(bName);
        case RoutineSortOrder.aToZ:
          return aName.compareTo(bName);
      }
    });
    return copy;
  }

  /// Derives concise "Best for" tags from [targetArea] and [level].
  List<String> bestForTags({
    required String targetArea,
    required String level,
  }) {
    final area = BodyArea.fromString(targetArea);
    final areaTags = switch (area) {
      BodyArea.neck => const ['Desk stiffness', 'Screen breaks'],
      BodyArea.shoulders => const ['Desk posture', 'Upper-body tension'],
      BodyArea.upperBack => const ['Slumped posture', 'Long sitting'],
      BodyArea.lowerBack => const ['Sitting relief', 'Morning stiffness'],
      BodyArea.wrists => const ['Typing breaks', 'Mouse strain'],
      BodyArea.legs => const ['Long sitting', 'Stiff hips & legs'],
    };
    final levelTag = switch (level.toLowerCase()) {
      'gentle' => 'Gentle pace',
      'moderate' => 'Moderate pace',
      'active' => 'Active pace',
      _ => level,
    };
    return [...areaTags, levelTag];
  }

  /// Scales [seconds] by [scale] (e.g. `0.75` for Easier, `1.0` for Standard),
  /// clamped to at least [minScaledStepSeconds] (5 seconds).
  int scaleStepSeconds(int seconds, double scale) {
    final scaled = (seconds * scale).round();
    return scaled.clamp(minScaledStepSeconds, maxScaledStepSeconds);
  }
}
