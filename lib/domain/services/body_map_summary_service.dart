import 'dart:convert';

import 'package:suvamove/domain/models/body_enums.dart';

/// Lightweight pure-Dart snapshot of a pain entry for [BodyMapSummaryService].
class PainEntrySnapshot {
  /// Creates a [PainEntrySnapshot].
  const PainEntrySnapshot({
    required this.id,
    required this.bodyArea,
    required this.side,
    required this.painLevel,
    required this.painType,
    required this.loggedAt,
  });

  /// Entry ID.
  final String id;

  /// Stored [BodyArea.name].
  final String bodyArea;

  /// Stored [BodySide.name].
  final String side;

  /// Pain intensity (0–10).
  final int painLevel;

  /// Stored [PainType.name].
  final String painType;

  /// Timestamp when the pain was logged.
  final DateTime loggedAt;
}

/// Summary backing the "Today" card above the Body Map.
class TodayPainSummary {
  /// Creates a [TodayPainSummary].
  const TodayPainSummary({
    required this.areasLoggedCount,
    required this.entryCount,
    this.averagePain,
  });

  /// Number of distinct body areas logged on the current local calendar day.
  final int areasLoggedCount;

  /// Total number of entries logged today.
  final int entryCount;

  /// Rounded average pain level across today's entries (`null` when none).
  final int? averagePain;

  /// Whether at least one pain check-in exists today.
  bool get hasEntriesToday => entryCount > 0;

  /// Formatted headline when entries exist today, e.g.
  /// `"Today: 2 areas logged · average 5"`.
  String get headline {
    final areaNoun = areasLoggedCount == 1 ? 'area' : 'areas';
    final avg = averagePain ?? 0;
    return 'Today: $areasLoggedCount $areaNoun logged · average $avg';
  }
}

/// Highest active pain zone highlighted by the "Needs attention" chip.
class NeedsAttentionZone {
  /// Creates a [NeedsAttentionZone].
  const NeedsAttentionZone({
    required this.zone,
    required this.painLevel,
  });

  /// Primary [BodyMapZone] corresponding to the highest pain area.
  final BodyMapZone zone;

  /// Latest pain level (1–10).
  final int painLevel;
}

/// Details displayed in the selected-zone card below the Body Map.
class ZoneDetailSummary {
  /// Creates a [ZoneDetailSummary].
  const ZoneDetailSummary({
    required this.zone,
    this.latestEntry,
    this.updatedLabel,
  });

  /// Selected [BodyMapZone].
  final BodyMapZone zone;

  /// Latest entry for `zone.libraryArea`, if any.
  final PainEntrySnapshot? latestEntry;

  /// Relative update string such as `"Updated today"` or `"Updated 2 days ago"`.
  final String? updatedLabel;
}

/// Pure domain calculations for the upgraded Body Map tab (Task E2).
class BodyMapSummaryService {
  /// Creates a [BodyMapSummaryService].
  const BodyMapSummaryService();

  /// Maximum number of usual pain areas logged by "Nothing hurts today".
  static const int maxUsualAreas = 3;

  /// Maximum number of recent zones shown in the "Recent areas" row.
  static const int maxRecentZones = 3;

  /// Maps a primary [BodyArea] to its canonical [BodyMapZone].
  static BodyMapZone primaryZoneForArea(BodyArea area) {
    return switch (area) {
      BodyArea.neck => BodyMapZone.neck,
      BodyArea.shoulders => BodyMapZone.shoulders,
      BodyArea.upperBack => BodyMapZone.upperBack,
      BodyArea.lowerBack => BodyMapZone.lowerBack,
      BodyArea.wrists => BodyMapZone.wrists,
      BodyArea.legs => BodyMapZone.legs,
    };
  }

  /// Returns `true` when [a] and [b] fall on the same local calendar day.
  bool isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  /// Computes [TodayPainSummary] from [entries] relative to [now].
  TodayPainSummary summarizeToday(
    List<PainEntrySnapshot> entries, {
    required DateTime now,
  }) {
    final todays = entries.where((e) => isSameLocalDay(e.loggedAt, now)).toList();
    if (todays.isEmpty) {
      return const TodayPainSummary(areasLoggedCount: 0, entryCount: 0);
    }

    final areas = <String>{};
    var sum = 0;
    for (final entry in todays) {
      areas.add(entry.bodyArea);
      sum += entry.painLevel;
    }
    final avg = (sum / todays.length).round();
    return TodayPainSummary(
      areasLoggedCount: areas.length,
      entryCount: todays.length,
      averagePain: avg,
    );
  }

  /// Parses up to [maxUsualAreas] distinct [BodyArea]s from a profile's
  /// `painAreasJson` string, falling back to `[BodyArea.neck]` when empty.
  List<BodyArea> resolveUsualAreas(String? painAreasJson) {
    final result = <BodyArea>[];
    if (painAreasJson != null && painAreasJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(painAreasJson);
        if (decoded is List) {
          for (final raw in decoded) {
            if (raw is! String) continue;
            BodyArea? match;
            for (final candidate in BodyArea.values) {
              if (candidate.name == raw) {
                match = candidate;
                break;
              }
            }
            if (match != null && !result.contains(match)) {
              result.add(match);
              if (result.length >= maxUsualAreas) break;
            }
          }
        }
      } catch (_) {
        // Ignore malformed JSON and use fallback below.
      }
    }
    if (result.isEmpty) {
      return const [BodyArea.neck];
    }
    return result;
  }

  /// Returns the subset of [usualAreas] that do not yet have any entry logged
  /// on [now]'s local calendar day, ensuring "Nothing hurts today" is
  /// idempotent for the day.
  List<BodyArea> areasMissingTodayCheckIn({
    required List<BodyArea> usualAreas,
    required List<PainEntrySnapshot> entries,
    required DateTime now,
  }) {
    final loggedTodayAreas = entries
        .where((e) => isSameLocalDay(e.loggedAt, now))
        .map((e) => e.bodyArea)
        .toSet();

    final capped = <BodyArea>[];
    for (final area in usualAreas) {
      if (!capped.contains(area)) {
        capped.add(area);
        if (capped.length >= maxUsualAreas) break;
      }
    }

    return capped
        .where((area) => !loggedTodayAreas.contains(area.name))
        .toList();
  }

  /// Computes the last [maxRecentZones] distinct logged zones ordered from
  /// most recent to oldest.
  List<BodyMapZone> recentZones(List<PainEntrySnapshot> entries) {
    if (entries.isEmpty) return const [];
    final sorted = [...entries]
      ..sort((a, b) => b.loggedAt.compareTo(a.loggedAt));
    final seen = <BodyMapZone>{};
    final result = <BodyMapZone>[];
    for (final entry in sorted) {
      final zone = primaryZoneForArea(BodyArea.fromString(entry.bodyArea));
      if (seen.add(zone)) {
        result.add(zone);
        if (result.length >= maxRecentZones) break;
      }
    }
    return result;
  }

  /// Finds the zone with the highest current pain level (> 0), breaking ties
  /// by most recent timestamp.
  NeedsAttentionZone? needsAttention(Map<String, PainEntrySnapshot> latestByArea) {
    PainEntrySnapshot? best;
    for (final entry in latestByArea.values) {
      if (entry.painLevel <= 0) continue;
      if (best == null ||
          entry.painLevel > best.painLevel ||
          (entry.painLevel == best.painLevel &&
              entry.loggedAt.isAfter(best.loggedAt))) {
        best = entry;
      }
    }
    if (best == null) return null;
    return NeedsAttentionZone(
      zone: primaryZoneForArea(BodyArea.fromString(best.bodyArea)),
      painLevel: best.painLevel,
    );
  }

  /// Formats a human-friendly relative update label such as `"Updated today"`,
  /// `"Updated 1 day ago"`, or `"Updated 2 days ago"`.
  String formatUpdatedAgo(DateTime loggedAt, {required DateTime now}) {
    final localNow = now.toLocal();
    final localLogged = loggedAt.toLocal();
    final todayDate = DateTime(localNow.year, localNow.month, localNow.day);
    final loggedDate =
        DateTime(localLogged.year, localLogged.month, localLogged.day);
    final diffDays = todayDate.difference(loggedDate).inDays;
    if (diffDays <= 0) return 'Updated today';
    if (diffDays == 1) return 'Updated 1 day ago';
    return 'Updated $diffDays days ago';
  }

  /// Builds [ZoneDetailSummary] for [zone] from [latestByArea] at [now].
  ZoneDetailSummary zoneDetail({
    required BodyMapZone zone,
    required Map<String, PainEntrySnapshot> latestByArea,
    required DateTime now,
  }) {
    final latest = latestByArea[zone.libraryArea.name];
    return ZoneDetailSummary(
      zone: zone,
      latestEntry: latest,
      updatedLabel: latest != null
          ? formatUpdatedAgo(latest.loggedAt, now: now)
          : null,
    );
  }
}
