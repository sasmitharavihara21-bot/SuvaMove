/// Pure-Dart schedule specification for break planning and notification generation.
///
/// Weekday bitmask convention ([daysMask]):
/// - Bit 0 (`1 << 0` = 1): Monday (`DateTime.monday == 1`)
/// - Bit 1 (`1 << 1` = 2): Tuesday
/// - Bit 2 (`1 << 2` = 4): Wednesday
/// - Bit 3 (`1 << 3` = 8): Thursday
/// - Bit 4 (`1 << 4` = 16): Friday
/// - Bit 5 (`1 << 5` = 32): Saturday
/// - Bit 6 (`1 << 6` = 64): Sunday (`DateTime.sunday == 7`)
class BreakScheduleSpec {
  /// Creates a [BreakScheduleSpec].
  const BreakScheduleSpec({
    required this.id,
    required this.label,
    required this.enabled,
    required this.intervalMinutes,
    required this.startMinuteOfDay,
    required this.endMinuteOfDay,
    required this.daysMask,
    this.routineId,
  });

  /// Unique schedule ID.
  final String id;

  /// User-facing schedule label (e.g. `"Workday"`).
  final String label;

  /// Whether the schedule is active.
  final bool enabled;

  /// Minutes between breaks (`15..240`).
  final int intervalMinutes;

  /// Active window start in minutes from midnight (`0..1439`).
  final int startMinuteOfDay;

  /// Active window end in minutes from midnight (`0..1439`, strictly after start).
  final int endMinuteOfDay;

  /// Bitmask of enabled weekdays (bit 0 = Monday .. bit 6 = Sunday).
  final int daysMask;

  /// Optional linked routine ID; `null` means Quick Reset.
  final String? routineId;
}

/// Represents the next upcoming break across one or more schedules.
class UpcomingBreak {
  /// Creates an [UpcomingBreak].
  const UpcomingBreak({
    required this.scheduleId,
    required this.label,
    required this.scheduledAt,
    this.routineId,
  });

  /// ID of the schedule producing this break.
  final String scheduleId;

  /// Label of the schedule producing this break.
  final String label;

  /// Concrete local timestamp of the next break.
  final DateTime scheduledAt;

  /// Linked routine ID, or `null` for Quick Reset.
  final String? routineId;
}

/// Pure-Dart service computing movement break occurrences and next-break times.
///
/// Weekday bitmask convention:
/// - Bit 0 (`1 << 0` = 1): Monday (`DateTime.monday == 1`)
/// - Bit 1 (`1 << 1` = 2): Tuesday
/// - Bit 2 (`1 << 2` = 4): Wednesday
/// - Bit 3 (`1 << 3` = 8): Thursday
/// - Bit 4 (`1 << 4` = 16): Friday
/// - Bit 5 (`1 << 5` = 32): Saturday
/// - Bit 6 (`1 << 6` = 64): Sunday (`DateTime.sunday == 7`)
class BreakScheduler {
  /// Creates a [BreakScheduler].
  const BreakScheduler();

  /// Bitmask for Monday–Friday (`0x1F`).
  static const int weekdaysMask = 0x1F;

  /// Bitmask for all 7 days (`0x7F`).
  static const int everyDayMask = 0x7F;

  /// Returns whether [schedule] has valid interval, active window, and weekday mask.
  bool isValidSpec(BreakScheduleSpec schedule) {
    if (!schedule.enabled) return false;
    if (schedule.daysMask <= 0 || (schedule.daysMask & 0x7F) == 0) return false;
    if (schedule.intervalMinutes <= 0) return false;
    if (schedule.startMinuteOfDay < 0 ||
        schedule.startMinuteOfDay >= 1440 ||
        schedule.endMinuteOfDay < 0 ||
        schedule.endMinuteOfDay >= 1440 ||
        schedule.endMinuteOfDay <= schedule.startMinuteOfDay) {
      return false;
    }
    return true;
  }

  /// Returns all concrete break [DateTime] occurrences for [schedule] within
  /// `[from, to]` (inclusive), aligned to `startMinuteOfDay + n * intervalMinutes`
  /// on enabled weekdays (`daysMask` bit 0 = Monday .. bit 6 = Sunday).
  ///
  /// Excludes disabled schedules, empty weekday masks, and invalid windows
  /// (crossing midnight is not supported; `endMinuteOfDay` must be strictly
  /// greater than `startMinuteOfDay`).
  List<DateTime> occurrencesBetween(
    BreakScheduleSpec schedule,
    DateTime from,
    DateTime to, {
    int? max,
  }) {
    if (!isValidSpec(schedule)) return const [];
    if (to.isBefore(from)) return const [];
    if (max != null && max <= 0) return const [];

    final startDay = DateTime(from.year, from.month, from.day);
    final endDay = DateTime(to.year, to.month, to.day);
    final results = <DateTime>[];

    for (var day = startDay;
        !day.isAfter(endDay);
        day = DateTime(day.year, day.month, day.day + 1)) {
      final dayBit = 1 << (day.weekday - 1);
      if ((schedule.daysMask & dayBit) == 0) {
        continue;
      }

      for (var minute = schedule.startMinuteOfDay;
          minute <= schedule.endMinuteOfDay;
          minute += schedule.intervalMinutes) {
        final slot = DateTime(
          day.year,
          day.month,
          day.day,
          minute ~/ 60,
          minute % 60,
        );
        if (slot.isBefore(from)) continue;
        if (slot.isAfter(to)) return results;

        results.add(slot);
        if (max != null && results.length >= max) {
          return results;
        }
      }
    }

    return results;
  }

  /// Returns the soonest upcoming occurrence strictly after [now] for [schedule].
  DateTime? nextOccurrence(BreakScheduleSpec schedule, DateTime now) {
    final from = now.add(const Duration(microseconds: 1));
    final to = DateTime(now.year, now.month, now.day + 8, 23, 59, 59);
    final list = occurrencesBetween(schedule, from, to, max: 1);
    return list.isEmpty ? null : list.first;
  }

  /// Returns the soonest upcoming break across all [schedules] strictly after [now].
  UpcomingBreak? nextBreakAcross(
    Iterable<BreakScheduleSpec> schedules,
    DateTime now,
  ) {
    UpcomingBreak? best;
    for (final schedule in schedules) {
      final next = nextOccurrence(schedule, now);
      if (next == null) continue;
      if (best == null || next.isBefore(best.scheduledAt)) {
        best = UpcomingBreak(
          scheduleId: schedule.id,
          label: schedule.label,
          scheduledAt: next,
          routineId: schedule.routineId,
        );
      }
    }
    return best;
  }

  /// Returns the next break [DateTime] strictly after [now], or `null` if
  /// disabled, the weekday mask is empty, or the active window is invalid.
  ///
  /// Crossing midnight is not supported (`endMinuteOfDay` must be strictly
  /// greater than `startMinuteOfDay`, both in `0..1439`).
  DateTime? nextBreakTime({
    required bool enabled,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
    required DateTime now,
  }) {
    return nextOccurrence(
      BreakScheduleSpec(
        id: '',
        label: '',
        enabled: enabled,
        intervalMinutes: intervalMinutes,
        startMinuteOfDay: startMinuteOfDay,
        endMinuteOfDay: endMinuteOfDay,
        daysMask: daysMask,
      ),
      now,
    );
  }

  /// Estimates how many breaks occur on an active day for the given window.
  int estimatedBreaksPerDay({
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
  }) {
    if (intervalMinutes <= 0 || endMinuteOfDay <= startMinuteOfDay) return 0;
    return ((endMinuteOfDay - startMinuteOfDay) ~/ intervalMinutes) + 1;
  }

  /// Formats [minuteOfDay] (`0..1439`) as `H:MM` (e.g. `9:00`, `17:30`).
  static String formatMinuteOfDay(int minuteOfDay) {
    final clamped = minuteOfDay.clamp(0, 1439);
    final h = clamped ~/ 60;
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// Formats [daysMask] into a concise human-readable range (e.g. `Mon–Fri`).
  static String formatDaysMask(int daysMask) {
    final masked = daysMask & 0x7F;
    if (masked == 0) return 'No days';
    if (masked == everyDayMask) return 'Every day';
    if (masked == weekdaysMask) return 'Mon–Fri';
    if (masked == 0x60) return 'Sat–Sun';

    const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final active = <int>[];
    for (var i = 0; i < 7; i++) {
      if ((masked & (1 << i)) != 0) active.add(i);
    }

    final parts = <String>[];
    var i = 0;
    while (i < active.length) {
      final start = active[i];
      var end = start;
      while (i + 1 < active.length && active[i + 1] == end + 1) {
        i++;
        end = active[i];
      }
      if (end - start >= 2) {
        parts.add('${names[start]}–${names[end]}');
      } else if (end == start + 1) {
        parts.add(names[start]);
        parts.add(names[end]);
      } else {
        parts.add(names[start]);
      }
      i++;
    }
    return parts.join(', ');
  }
}
