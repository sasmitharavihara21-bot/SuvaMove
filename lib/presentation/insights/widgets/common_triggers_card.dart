import 'package:flutter/material.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';

/// Displays up to 3 trigger tags that may be linked with higher logged pain
/// levels, using cautious, non-medical language.
class CommonTriggersCard extends StatelessWidget {
  /// Creates a [CommonTriggersCard].
  const CommonTriggersCard({
    required this.triggers,
    super.key,
  });

  /// Ranked trigger correlations meeting the minimum threshold.
  final List<TriggerCorrelationItem> triggers;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SuvaCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Common triggers', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Based on your logs, these tags may be linked with higher discomfort:',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < triggers.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.label_outline,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${triggers[i].label} · average '
                    '${triggers[i].withTagAverage.toStringAsFixed(1)} vs '
                    '${triggers[i].withoutTagAverage.toStringAsFixed(1)}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
