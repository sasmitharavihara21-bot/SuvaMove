import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/insights_summary_service.dart';

/// Card summarizing the user's most recently completed guided session.
class LastSessionCard extends StatelessWidget {
  /// Creates a [LastSessionCard].
  const LastSessionCard({
    required this.lastSession,
    required this.onTapSession,
    super.key,
  });

  /// Latest completed session, or `null` if none exists.
  final LastSessionInsight? lastSession;

  /// Callback invoked when the card is tapped to open the linked routine.
  final VoidCallback onTapSession;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;
    final session = lastSession;

    if (session == null) {
      return SuvaCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Last session', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Complete a guided mobility session to see how your logged pain responds.',
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      );
    }

    final areaLabel = InsightsSummaryService.areaLabel(session.bodyArea);
    final diff = session.difference;
    final changeText = diff == null
        ? 'No post-check'
        : diff > 0
            ? 'Down $diff ${diff == 1 ? 'point' : 'points'}'
            : diff < 0
                ? 'Up ${diff.abs()} ${diff.abs() == 1 ? 'point' : 'points'}'
                : 'No change';
    final changeIcon = diff == null
        ? Icons.remove
        : diff > 0
            ? Icons.arrow_downward_rounded
            : diff < 0
                ? Icons.arrow_upward_rounded
                : Icons.arrow_forward_rounded;
    final badgeBg = diff != null && diff > 0
        ? painColors.mild.withValues(alpha: 0.16)
        : diff != null && diff < 0
            ? painColors.strong.withValues(alpha: 0.16)
            : theme.colorScheme.surfaceContainerHighest;

    return Semantics(
      button: true,
      label:
          'Last session: ${session.routineName}, $areaLabel, before ${session.painBefore}, after ${session.painAfter ?? 'not logged'}, $changeText',
      child: SuvaCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTapSession,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Last session',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  session.routineName,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(areaLabel, style: theme.textTheme.bodySmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      session.painAfter != null
                          ? 'Before ${session.painBefore} → After ${session.painAfter}'
                          : 'Before ${session.painBefore}',
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ).tabular,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: badgeBg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(changeIcon, size: 15),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              changeText,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
