import 'dart:convert';

import 'package:suvamove/domain/services/break_scheduler.dart';

/// Target resolved from a notification tap or action payload.
class NotificationTapTarget {
  /// Creates a [NotificationTapTarget].
  const NotificationTapTarget({
    required this.type,
    this.routineId,
  });

  /// Payload type: `'break'` or `'daily_checkin'`.
  final String type;

  /// Target routine ID or `'quick-reset'` for `'break'` notifications.
  final String? routineId;

  /// Whether this tap came from the daily check-in reminder.
  bool get isDailyCheckIn => type == 'daily_checkin';
}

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

  /// Start of reserved notification ID range (never used by break schedules).
  static const int reservedMinId = 900000;

  /// End of reserved notification ID range (never used by break schedules).
  static const int reservedMaxId = 900999;

  /// Reserved notification ID for the daily check-in reminder.
  static const int dailyCheckInNotificationId = 900001;

  /// Reserved notification ID for "Snooze 10 min".
  static const int snoozeNotificationId = 900100;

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
    var id = positive == 0 ? 1 : positive;
    if (id >= reservedMinId && id <= reservedMaxId) {
      id += (reservedMaxId - reservedMinId) + 1;
    }
    return id;
  }

  /// Computes the next local [DateTime] for a daily check-in at [hour]:[minute].
  static DateTime nextDailyCheckInTime(DateTime now, int hour, int minute) {
    final local = now.toLocal();
    final candidate = DateTime(local.year, local.month, local.day, hour, minute);
    if (candidate.isAfter(local)) {
      return candidate;
    }
    return candidate.add(const Duration(days: 1));
  }

  /// JSON payload for the daily check-in notification.
  static String dailyCheckInPayload() =>
      jsonEncode({'type': 'daily_checkin'});

  /// Parses a notification [payload] into a [NotificationTapTarget], or
  /// returns `null` if invalid.
  static NotificationTapTarget? parseTapTarget(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        final type = decoded['type'];
        if (type == 'daily_checkin') {
          return const NotificationTapTarget(type: 'daily_checkin');
        }
        final routineId = decoded['routineId'];
        if (routineId is String && routineId.isNotEmpty) {
          return NotificationTapTarget(
            type: type is String ? type : 'break',
            routineId: routineId,
          );
        }
      }
    } catch (_) {
      // Ignore malformed payloads.
    }
    return null;
  }

  /// Extracts the target session route ID (`routineId` or `'quick-reset'`)
  /// from a notification [payload], or returns `null` if invalid.
  static String? parseRoutineIdFromPayload(String? payload) {
    return parseTapTarget(payload)?.routineId;
  }
}

class _Candidate {
  const _Candidate({required this.schedule, required this.scheduledAt});

  final BreakScheduleSpec schedule;
  final DateTime scheduledAt;
}
