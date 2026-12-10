import 'package:flutter/material.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';

/// Displays the `"This week"` recap card: sessions completed, active minutes,
/// average pain change vs last week, and one gentle highlight.
class WeeklyRecapCard extends StatelessWidget {
  /// Creates a [WeeklyRecapCard].
  const WeeklyRecapCard({
    required this.recap,
    super.key,
  });

  /// Computed 7-day recap summary.
  final WeeklyRecapSummary recap;

  String _formatPainChange(double? change) {
    if (change == null) return '—';
    if (change.abs() < 0.05) return '0.0';
    final prefix = change > 0 ? '+' : '';
    return '$prefix${change.toStringAsFixed(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final changeText = _formatPainChange(recap.painChangeVsLastWeek);

    return SuvaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('This week', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _RecapStat(
                label: 'Sessions',
                value: '${recap.sessionsCompleted}',
              ),
              _RecapStat(
                label: 'Active min',
                value: '${recap.activeMinutes}',
              ),
              _RecapStat(
                label: 'Pain vs last wk',
                value: changeText,
              ),
            ],
          ),
          if (recap.highlight.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              recap.highlight,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RecapStat extends StatelessWidget {
  const _RecapStat({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}
