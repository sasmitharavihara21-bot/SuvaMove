/// Pure-Dart utility for summing and formatting routine durations.
class RoutineDurationCalculator {
  /// Creates a [RoutineDurationCalculator].
  const RoutineDurationCalculator();

  /// Returns the sum of [itemDurationsSeconds], clamping negatives to zero.
  int totalSeconds(Iterable<int> itemDurationsSeconds) {
    var total = 0;
    for (final seconds in itemDurationsSeconds) {
      if (seconds > 0) {
        total += seconds;
      }
    }
    return total;
  }

  /// Formats [seconds] as `"X min Y s"`, `"X min"`, or `"Y s"`.
  String formatDuration(int seconds) {
    if (seconds <= 0) return '0 s';
    final minutes = seconds ~/ 60;
    final remainingSeconds = seconds % 60;
    if (minutes == 0) {
      return '$remainingSeconds s';
    }
    if (remainingSeconds == 0) {
      return '$minutes min';
    }
    return '$minutes min $remainingSeconds s';
  }
}
