import 'package:suvamove/domain/models/domain_records.dart';

/// Direction of pain change across two consecutive periods.
enum TrendLabel {
  /// Average pain decreased by at least [PainTrendService.improvementThreshold].
  improving('Improving'),

  /// Average pain changed by less than 1.0 point.
  steady('Steady'),

  /// Average pain increased by at least [PainTrendService.worseningThreshold].
  worse('Worse');

  const TrendLabel(this.label);

  /// User-facing display label.
  final String label;
}

/// Daily aggregated pain point for charting.
class DailyPainPoint {
  /// Creates a [DailyPainPoint].
  const DailyPainPoint({
    required this.day,
    required this.averageLevel,
    required this.count,
  });

  /// UTC calendar day (midnight).
  final DateTime day;

  /// Mean pain level on [day].
  final double averageLevel;

  /// Number of check-ins on [day].
  final int count;
}

/// Result of a [PainTrendService.analyze] calculation.
class PainTrendSummary {
  /// Creates a [PainTrendSummary].
  const PainTrendSummary({
    required this.bodyArea,
    required this.periodDays,
    required this.currentAverage,
    required this.previousAverage,
    required this.change,
    required this.trend,
    required this.dailySeries,
  });

  /// Target body area (or `'all'` when unfiltered).
  final String bodyArea;

  /// Window length in days (typically 7 or 30).
  final int periodDays;

  /// Average pain in the current period, or `null` if no entries exist.
  final double? currentAverage;

  /// Average pain in the preceding period, or `null` if no entries exist.
  final double? previousAverage;

  /// `currentAverage - previousAverage`, or `null` if either period is empty.
  final double? change;

  /// Classified [TrendLabel].
  final TrendLabel trend;

  /// Chronological daily averages within the current period.
  final List<DailyPainPoint> dailySeries;
}

/// Pure-Dart service computing pain averages, period-over-period change,
/// trend classification, and daily chart series.
class PainTrendService {
  /// Creates a [PainTrendService].
  const PainTrendService();

  /// Change `<= -1.0` indicates meaningful improvement.
  static const double improvementThreshold = -1.0;

  /// Change `>= +1.0` indicates worsening discomfort.
  static const double worseningThreshold = 1.0;

  /// Analyzes [entries] for [bodyArea] (or all areas when `null`/`'all'`) over
  /// [periodDays] ending at [now], comparing against the previous [periodDays].
  PainTrendSummary analyze(
    List<PainRecord> entries, {
    String? bodyArea,
    int periodDays = 7,
    required DateTime now,
  }) {
    final endUtc = now.toUtc();
    final currentStart = endUtc.subtract(Duration(days: periodDays));
    final previousStart = currentStart.subtract(Duration(days: periodDays));

    final areaFiltered = (bodyArea == null || bodyArea == 'all')
        ? entries
        : entries.where((e) => e.bodyArea == bodyArea).toList();

    final currentEntries = areaFiltered.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(currentStart) && !t.isAfter(endUtc);
    }).toList();

    final previousEntries = areaFiltered.where((e) {
      final t = e.loggedAt.toUtc();
      return !t.isBefore(previousStart) && t.isBefore(currentStart);
    }).toList();

    final currentAvg = _average(currentEntries);
    final previousAvg = _average(previousEntries);
    final double? change = (currentAvg != null && previousAvg != null)
        ? currentAvg - previousAvg
        : null;

    final trend = _classify(change);
    final series = _buildDailySeries(currentEntries);

    return PainTrendSummary(
      bodyArea: bodyArea ?? 'all',
      periodDays: periodDays,
      currentAverage: currentAvg,
      previousAverage: previousAvg,
      change: change,
      trend: trend,
      dailySeries: series,
    );
  }

  double? _average(List<PainRecord> list) {
    if (list.isEmpty) return null;
    final sum = list.fold<int>(0, (acc, e) => acc + e.painLevel);
    return sum / list.length;
  }

  TrendLabel _classify(double? change) {
    if (change == null) return TrendLabel.steady;
    if (change <= improvementThreshold) return TrendLabel.improving;
    if (change >= worseningThreshold) return TrendLabel.worse;
    return TrendLabel.steady;
  }

  List<DailyPainPoint> _buildDailySeries(List<PainRecord> list) {
    if (list.isEmpty) return const [];
    final grouped = <DateTime, List<int>>{};
    for (final item in list) {
      final t = item.loggedAt.toUtc();
      final day = DateTime.utc(t.year, t.month, t.day);
      grouped.putIfAbsent(day, () => []).add(item.painLevel);
    }

    final days = grouped.keys.toList()..sort();
    return days.map((day) {
      final levels = grouped[day]!;
      final avg = levels.reduce((a, b) => a + b) / levels.length;
      return DailyPainPoint(
        day: day,
        averageLevel: avg,
        count: levels.length,
      );
    }).toList();
  }
}
