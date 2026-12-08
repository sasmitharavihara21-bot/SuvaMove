import 'dart:convert';

import 'package:suvamove/domain/services/break_scheduler.dart';

/// A single planned local break notification ready for OS scheduling.
class PlannedBreakNotification {
  /// Creates a [PlannedBreakNotification].
  const PlannedBreakNotification({
    required this.id,
    required this.scheduleId,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payload,
  });

  /// Stable positive 31-bit notification ID derived from `(scheduleId, scheduledAt)`.
  final int id;

  /// Source break schedule ID.
  final String scheduleId;

  /// Scheduled local delivery timestamp.
  final DateTime scheduledAt;

  /// Notification title.
  final String title;

  /// Notification body text.
  final String body;

  /// JSON-encoded tap payload containing `routineId` or `"quick-reset"`.
  final String payload;
}

/// Pure-Dart planner generating the next 48 hours of break notifications
/// capped at [maxNotifications] (Android limits queued alarms per app).
class BreakNotificationPlanner {
  /// Creates a [BreakNotificationPlanner].
  const BreakNotificationPlanner({
    this._scheduler = const BreakScheduler(),
  });

  /// Maximum number of notifications planned per sync window.
  static const int maxNotifications = 60;

  /// Planning lookahead window.
  static const Duration lookahead = Duration(hours: 48);

  static const List<String> _titles = [
    'Time to move',
    'Movement break',
    'Stretch & reset',
    'Posture check',
  ];

  final BreakScheduler _scheduler;

  /// Plans chronological notifications for all enabled [schedules] within
  /// `(now, now + 48h]`, capped at [maxNotifications].
  ///
  /// [routineNames] maps `routineId -> routine.name` for friendly body copy.
  List<PlannedBreakNotification> plan({
    required Iterable<BreakScheduleSpec> schedules,
    required DateTime now,
    Map<String, String> routineNames = const {},
  }) {
    final from = now.add(const Duration(microseconds: 1));
    final to = now.add(lookahead);
    final candidates = <_Candidate>[];

    for (final schedule in schedules) {
      if (!schedule.enabled) continue;
      final times = _scheduler.occurrencesBetween(
        schedule,
        from,
        to,
        max: maxNotifications,
      );
      for (final at in times) {
        candidates.add(_Candidate(schedule: schedule, scheduledAt: at));
      }
    }

    candidates.sort((a, b) {
      final timeCmp = a.scheduledAt.compareTo(b.scheduledAt);
      if (timeCmp != 0) return timeCmp;
      return a.schedule.id.compareTo(b.schedule.id);
    });

    final capped = candidates.take(maxNotifications).toList();
    final result = <PlannedBreakNotification>[];

    for (var i = 0; i < capped.length; i++) {
      final item = capped[i];
      final schedule = item.schedule;
      final routineId = schedule.routineId;
      final hasRoutine = routineId != null && routineId.isNotEmpty;
      final routineName = hasRoutine ? routineNames[routineId] : null;

      final title = _titles[i % _titles.length];
      final body = routineName != null && routineName.isNotEmpty
          ? '$routineName · 2 min'
          : 'Take a 2-minute stretch break';

      final payload = jsonEncode({
        'type': 'break',
        'routineId': hasRoutine ? routineId : 'quick-reset',
      });

      result.add(
        PlannedBreakNotification(
          id: stableNotificationId(schedule.id, item.scheduledAt),
          scheduleId: schedule.id,
          scheduledAt: item.scheduledAt,
          title: title,
          body: body,
          payload: payload,
        ),
      );
    }

    return result;
  }

  /// Computes a deterministic positive 31-bit integer ID from [scheduleId]
  /// and [scheduledAt] (minute precision) so re-planning never duplicates.
  static int stableNotificationId(String scheduleId, DateTime scheduledAt) {
    final utcMinute = scheduledAt.toUtc().millisecondsSinceEpoch ~/ 60000;
    final key = '$scheduleId|$utcMinute';
    var hash = 0x811c9dc5;
    for (var i = 0; i < key.length; i++) {
      hash ^= key.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    final positive = hash & 0x7FFFFFFF;
    return positive == 0 ? 1 : positive;
  }

  /// Extracts the target session route ID (`routineId` or `'quick-reset'`)
  /// from a notification [payload], or returns `null` if invalid.
  static String? parseRoutineIdFromPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        final routineId = decoded['routineId'];
        if (routineId is String && routineId.isNotEmpty) {
          return routineId;
        }
      }
    } catch (_) {
      // Ignore malformed payloads.
    }
    return null;
  }
}

class _Candidate {
  const _Candidate({required this.schedule, required this.scheduledAt});

  final BreakScheduleSpec schedule;
  final DateTime scheduledAt;
}
