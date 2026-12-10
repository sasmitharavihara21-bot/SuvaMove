import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/insights_models.dart';

/// Responsive row/wrap of monthly session statistics cards.
class StatsRow extends StatelessWidget {
  /// Creates a [StatsRow].
  const StatsRow({
    required this.sessionInsight,
    super.key,
  });

  /// Aggregated session metrics.
  final SessionInsight sessionInsight;

  @override
  Widget build(BuildContext context) {
    final best = sessionInsight.bestImprovement;
    final bestText = best != null ? '−${best.improvement} pts' : '—';

    return LayoutBuilder(
      builder: (context, constraints) {
        final textScale = MediaQuery.textScalerOf(context).scale(1);
        final stacked = constraints.maxWidth < 340 || textScale >= 1.5;

        final cards = [
          _StatTile(
            label: 'Sessions this month',
            value: '${sessionInsight.sessionsThisMonth}',
            icon: Icons.check_circle_outline,
          ),
          _StatTile(
            label: 'Active minutes',
            value: '${sessionInsight.totalActiveMinutes} min',
            icon: Icons.timer_outlined,
          ),
          _StatTile(
            label: 'Best improvement',
            value: bestText,
            icon: Icons.trending_down_rounded,
          ),
        ];

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                cards[i],
                if (i < cards.length - 1) const SizedBox(height: 10),
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: cards[0]),
            const SizedBox(width: 10),
            Expanded(child: cards[1]),
            const SizedBox(width: 10),
            Expanded(child: cards[2]),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label: $value',
      child: SuvaCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: theme.colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ).tabular,
            ),
            const SizedBox(height: 2),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
