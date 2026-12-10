import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/insights_summary_service.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';

/// Pain trend card displaying period average headline, trend badge, `fl_chart`
/// [LineChart], screen-reader description, and an accessible table toggle.
class TrendCard extends StatefulWidget {
  /// Creates a [TrendCard].
  const TrendCard({
    required this.summary,
    super.key,
  });

  /// Active insights summary.
  final InsightsSummary summary;

  @override
  State<TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<TrendCard> {
  bool _showTable = false;

  static const List<Color> _seriesColors = [
    SuvaTheme.coral,
    SuvaTheme.navy,
    Color(0xFF2B7A78),
    Color(0xFF8B5CF6),
    Color(0xFFD97706),
    Color(0xFF0E7490),
  ];

  static const List<List<int>?> _dashPatterns = [
    null,
    [6, 4],
    [2, 3],
    [10, 4, 2, 4],
    [4, 4],
    [8, 3, 2, 3, 2, 3],
  ];

  static const List<String> _patternNames = [
    'solid',
    'dashed',
    'dotted',
    'dash-dot',
    'short-dash',
    'long-dash',
  ];

  String _formatHeadline(AreaInsight insight) {
    final curr = insight.currentAverage;
    if (curr == null) return 'No check-ins in this period';
    final prev = insight.previousAverage;
    if (prev == null) return '${curr.toStringAsFixed(1)} avg';
    return '${prev.toStringAsFixed(1)} → ${curr.toStringAsFixed(1)}';
  }

  String _buildSemanticsDescription(AreaInsight insight) {
    final areaName = InsightsSummaryService.areaLabel(insight.area);
    final periodText = widget.summary.period == InsightsPeriod.days7
        ? 'seven days'
        : 'thirty days';

    if (insight.currentAverage == null) {
      return '$areaName has no logged pain check-ins over the last $periodText.';
    }

    final buffer = StringBuffer();
    if (insight.previousAverage != null) {
      final verb = insight.trend == TrendLabel.improving
          ? 'fell'
          : insight.trend == TrendLabel.worse
              ? 'rose'
              : 'moved';
      buffer.write(
        '$areaName pain $verb from ${insight.previousAverage!.toStringAsFixed(1)} '
        'to ${insight.currentAverage!.toStringAsFixed(1)} over $periodText. ',
      );
    } else {
      buffer.write(
        '$areaName average pain is ${insight.currentAverage!.toStringAsFixed(1)} over $periodText. ',
      );
    }

    final dayFmt = DateFormat('EEE d');
    final points = insight.dailySeries
        .where((d) => d.averageLevel != null)
        .map((d) => '${dayFmt.format(d.day)}: ${d.averageLevel!.toStringAsFixed(1)}')
        .join(', ');
    if (points.isNotEmpty) {
      buffer.write('Daily averages: $points.');
    }
    return buffer.toString();
  }

  List<LineChartBarData> _buildBars() {
    final summary = widget.summary;
    final showMulti = summary.selectedArea == 'all' &&
        summary.loggedAreas.length > 1;

    if (!showMulti) {
      return [
        _barForSeries(
          summary.selectedAreaInsight.dailySeries,
          color: SuvaTheme.coral,
          dashArray: null,
        ),
      ];
    }

    final bars = <LineChartBarData>[];
    for (var i = 0; i < summary.loggedAreas.length; i++) {
      final area = summary.loggedAreas[i];
      final areaInsight = summary.areaInsights[area];
      if (areaInsight == null) continue;
      bars.add(
        _barForSeries(
          areaInsight.dailySeries,
          color: _seriesColors[i % _seriesColors.length],
          dashArray: _dashPatterns[i % _dashPatterns.length],
        ),
      );
    }
    return bars;
  }

  LineChartBarData _barForSeries(
    List<DailyPainSlot> slots, {
    required Color color,
    required List<int>? dashArray,
  }) {
    final spots = <FlSpot>[];
    for (var i = 0; i < slots.length; i++) {
      final level = slots[i].averageLevel;
      if (level == null) {
        spots.add(FlSpot.nullSpot);
      } else {
        spots.add(FlSpot(i.toDouble(), level));
      }
    }

    return LineChartBarData(
      spots: spots,
      isCurved: true,
      preventCurveOverShooting: true,
      color: color,
      barWidth: 3,
      dashArray: dashArray,
      isStrokeCapRound: true,
      dotData: const FlDotData(show: true),
      belowBarData: BarAreaData(show: false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insight = widget.summary.selectedAreaInsight;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final slots = insight.dailySeries;
    final showMulti = widget.summary.selectedArea == 'all' &&
        widget.summary.loggedAreas.length > 1;
    final hasAnyPoint = slots.any((s) => s.averageLevel != null);

    return SuvaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Pain trend',
                  style: theme.textTheme.titleMedium,
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: () => setState(() => _showTable = !_showTable),
                  icon: Icon(
                    _showTable ? Icons.show_chart : Icons.table_rows_outlined,
                    size: 18,
                  ),
                  label: Text(_showTable ? 'View as chart' : 'View as table'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                _formatHeadline(insight),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ).tabular,
              ),
              _TrendTag(insight: insight),
            ],
          ),
          if (insight.highestLevel != null && insight.lowestLevel != null) ...[
            const SizedBox(height: 4),
            Text(
              '${insight.entryCount} ${insight.entryCount == 1 ? 'check-in' : 'check-ins'} · Range ${insight.lowestLevel}–${insight.highestLevel}',
              style: theme.textTheme.bodySmall?.tabular,
            ),
          ],
          const SizedBox(height: 16),
          if (!hasAnyPoint)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No pain check-ins logged in this period yet.',
                style: theme.textTheme.bodyMedium,
              ),
            )
          else if (_showTable)
            _AccessiblePainTable(slots: slots)
          else ...[
            Semantics(
              label: _buildSemanticsDescription(insight),
              child: SizedBox(
                height: 210,
                child: LineChart(
                  LineChartData(
                    minX: 0,
                    maxX: (slots.length - 1).toDouble(),
                    minY: 0,
                    maxY: 10,
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: 2,
                      getDrawingHorizontalLine: (_) => FlLine(
                        color: theme.colorScheme.outlineVariant,
                        strokeWidth: 1,
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      rightTitles: const AxisTitles(
                        sideTitles: SideTitles(showTitles: false),
                      ),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: 2,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) => Text(
                            value.toInt().toString(),
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          interval: widget.summary.period == InsightsPeriod.days7
                              ? 1
                              : 7,
                          reservedSize: 28,
                          getTitlesWidget: (value, meta) {
                            final idx = value.round();
                            if (idx < 0 || idx >= slots.length) {
                              return const SizedBox.shrink();
                            }
                            final day = slots[idx].day;
                            final label =
                                widget.summary.period == InsightsPeriod.days7
                                    ? DateFormat('E').format(day)
                                    : DateFormat('d MMM').format(day);
                            return Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Text(
                                label,
                                style: theme.textTheme.bodySmall,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    lineTouchData: LineTouchData(
                      enabled: true,
                      touchTooltipData: LineTouchTooltipData(
                        getTooltipColor: (_) => SuvaTheme.navy,
                        getTooltipItems: (touchedSpots) =>
                            touchedSpots.map((spot) {
                          final idx = spot.x.round().clamp(0, slots.length - 1);
                          final dayText =
                              DateFormat('EEE d').format(slots[idx].day);
                          final valText = spot.y.toStringAsFixed(1);
                          return LineTooltipItem(
                            '$dayText · pain $valText',
                            const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    lineBarsData: _buildBars(),
                  ),
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                ),
              ),
            ),
            if (showMulti) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: List.generate(widget.summary.loggedAreas.length, (i) {
                  final area = widget.summary.loggedAreas[i];
                  final color = _seriesColors[i % _seriesColors.length];
                  final pattern = _patternNames[i % _patternNames.length];
                  return Semantics(
                    label:
                        '${InsightsSummaryService.areaLabel(area)}, $pattern line',
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 4,
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${InsightsSummaryService.areaLabel(area)} ($pattern)',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _TrendTag extends StatelessWidget {
  const _TrendTag({required this.insight});

  final AreaInsight insight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;

    final trend = insight.trend;
    if (trend == null) {
      return _Pill(
        icon: Icons.info_outline,
        label: 'Not enough data yet',
        background: theme.colorScheme.surfaceContainerHighest,
        foreground: theme.colorScheme.onSurface,
      );
    }

    return switch (trend) {
      TrendLabel.improving => _Pill(
          icon: Icons.trending_down_rounded,
          label: trend.label,
          background: painColors.mild.withValues(alpha: 0.16),
          foreground: theme.colorScheme.onSurface,
        ),
      TrendLabel.steady => _Pill(
          icon: Icons.trending_flat_rounded,
          label: trend.label,
          background: theme.colorScheme.surfaceContainerHighest,
          foreground: theme.colorScheme.onSurface,
        ),
      TrendLabel.worse => _Pill(
          icon: Icons.trending_up_rounded,
          label: trend.label,
          background: painColors.strong.withValues(alpha: 0.16),
          foreground: theme.colorScheme.onSurface,
        ),
    };
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: foreground),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AccessiblePainTable extends StatelessWidget {
  const _AccessiblePainTable({required this.slots});

  final List<DailyPainSlot> slots;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fmt = DateFormat('EEE, d MMM');

    return Column(
      children: slots.map((slot) {
        final valueText = slot.averageLevel != null
            ? '${slot.averageLevel!.toStringAsFixed(1)} / 10'
            : 'No entry';
        return Semantics(
          label: '${fmt.format(slot.day)}, pain $valueText',
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    fmt.format(slot.day),
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Text(
                  valueText,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: slot.averageLevel != null
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
