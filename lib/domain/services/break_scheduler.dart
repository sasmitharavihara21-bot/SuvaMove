/// Pure-Dart service computing the next scheduled movement break timestamp.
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
    if (!enabled) return null;
    if (daysMask <= 0 || (daysMask & 0x7F) == 0) return null;
    if (intervalMinutes <= 0) return null;
    if (startMinuteOfDay < 0 ||
        startMinuteOfDay >= 1440 ||
        endMinuteOfDay < 0 ||
        endMinuteOfDay >= 1440 ||
        endMinuteOfDay <= startMinuteOfDay) {
      return null;
    }

    for (var dayOffset = 0; dayOffset <= 7; dayOffset++) {
      final candidateDate = DateTime(
        now.year,
        now.month,
        now.day,
      ).add(Duration(days: dayOffset));

      final dayBit = 1 << (candidateDate.weekday - 1);
      if ((daysMask & dayBit) == 0) {
        continue;
      }

      for (var minute = startMinuteOfDay;
          minute <= endMinuteOfDay;
          minute += intervalMinutes) {
        final slot = DateTime(
          candidateDate.year,
          candidateDate.month,
          candidateDate.day,
          minute ~/ 60,
          minute % 60,
        );
        if (slot.isAfter(now)) {
          return slot;
        }
      }
    }

    return null;
  }
}
