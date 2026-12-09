import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/insights_models.dart';

/// Displays average pain reduction per routine using a [BarChart] and
/// accessible summary rows.
class RoutineEffectivenessCard extends StatelessWidget {
  /// Creates a [RoutineEffectivenessCard].
  const RoutineEffectivenessCard({
    required this.routines,
    super.key,
  });

  /// Ordered routine effectiveness list.
  final List<RoutineEffectiveness> routines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    if (routines.isEmpty) {
      return SuvaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Routine effectiveness', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Log pre- and post-session pain check-ins to see which routines may ease your discomfort most.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      );
    }

    final top = routines.take(5).toList();
    final maxVal = top
        .map((e) => e.averageImprovement.abs())
        .fold<double>(2.0, (a, b) => b > a ? b : a)
        .ceilToDouble();

    return SuvaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Routine effectiveness', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Average logged pain drop per routine',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          Semantics(
            label: top
                .map(
                  (r) =>
                      '${r.routineName}: ${r.averageImprovement.toStringAsFixed(1)} points across ${r.sessionCount} sessions',
                )
                .join('. '),
            child: SizedBox(
              height: 160,
              child: BarChart(
                BarChartData(
                  maxY: maxVal,
                  minY: 0,
                  gridData: FlGridData(
                    show: true,
                    drawVerticalLine: false,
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
                        reservedSize: 28,
                        getTitlesWidget: (v, _) => Text(
                          v.toInt().toString(),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 28,
                        getTitlesWidget: (value, _) {
                          final idx = value.round();
                          if (idx < 0 || idx >= top.length) {
                            return const SizedBox.shrink();
                          }
                          final name = top[idx].routineName;
                          final short = name.length > 10
                              ? '${name.substring(0, 9)}…'
                              : name;
                          return Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(short, style: theme.textTheme.bodySmall),
                          );
                        },
                      ),
                    ),
                  ),
                  barGroups: List.generate(top.length, (i) {
                    final item = top[i];
                    final y = item.averageImprovement < 0
                        ? 0.0
                        : item.averageImprovement;
                    return BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: y,
                          color: SuvaTheme.coral,
                          width: 18,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6),
                          ),
                        ),
                      ],
                    );
                  }),
                ),
                duration: reduceMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
              ),
            ),
          ),
          const SizedBox(height: 12),
          ...top.map((item) {
            final sign = item.averageImprovement >= 0 ? '−' : '+';
            final value = item.averageImprovement.abs().toStringAsFixed(1);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 2,
                  children: [
                    Text(
                      item.routineName,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '$sign$value pts · ${item.sessionCount} ${item.sessionCount == 1 ? 'session' : 'sessions'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
