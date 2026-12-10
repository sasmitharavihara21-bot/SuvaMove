import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_pain_calendar.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/insights_summary_service.dart';
import 'package:suvamove/presentation/insights/widgets/common_triggers_card.dart';
import 'package:suvamove/presentation/insights/widgets/highlights_card.dart';
import 'package:suvamove/presentation/insights/widgets/last_session_card.dart';
import 'package:suvamove/presentation/insights/widgets/routine_effectiveness_card.dart';
import 'package:suvamove/presentation/insights/widgets/stats_row.dart';
import 'package:suvamove/presentation/insights/widgets/trend_card.dart';
import 'package:suvamove/presentation/insights/widgets/weekly_recap_card.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

/// Recovery Insights screen (`/insights` tab) presenting pain trends,
/// session impact, monthly stats, break reminders summary, and highlights.
class InsightsScreen extends ConsumerWidget {
  /// Creates an [InsightsScreen].
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final summaryAsync = ref.watch(insightsSummaryProvider);
    final filter = ref.watch(insightsFilterProvider);
    final syncStatus = ref.watch(syncStatusProvider).asData?.value ??
        const SyncStatus.synced(null);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recovery'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: SuvaSyncChip(
                status: syncStatus,
                onTap: () => ref.read(syncServiceProvider).syncNow(),
              ),
            ),
          ),
        ],
      ),
      body: summaryAsync.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            SkeletonLoader(height: 220),
            SizedBox(height: 16),
            SkeletonLoader(height: 120),
            SizedBox(height: 16),
            SkeletonLoader(height: 160),
          ],
        ),
        error: (error, _) => ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () {
            ref.invalidate(insightsPainEntriesProvider);
            ref.invalidate(sessionsProvider);
          },
        ),
        data: (summary) {
          if (summary.isCompletelyEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.read(syncServiceProvider).syncNow(),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 96),
                children: [
                  EmptyState(
                    icon: Icons.insights_outlined,
                    illustration: EmptyIllustrationKind.noInsights,
                    title: 'Log your first pain check-in',
                    message:
                        'Track how your body feels and complete guided sessions to see your recovery trends here.',
                    actionLabel: 'Go to Body Map',
                    onAction: () => context.go('/body'),
                  ),
                ],
              ),
            );
          }

          final areaOptions = <String>['all', ...summary.loggedAreas];
          final filterNotifier = ref.read(insightsFilterProvider.notifier);
          final weeklyRecap = ref.watch(weeklyRecapProvider);
          final calendarGrid = ref.watch(insightsCalendarGridProvider);
          final commonTriggers = ref.watch(commonTriggersProvider);
          final now = ref.watch(clockProvider)();

          return RefreshIndicator(
            onRefresh: () => ref.read(syncServiceProvider).syncNow(),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
              children: [
                Text(
                  'Track your logged pain and movement patterns over time.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: areaOptions.map((area) {
                      final selected = summary.selectedArea == area;
                      final label = area == 'all'
                          ? 'All'
                          : InsightsSummaryService.areaLabel(area);
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 44),
                          child: ChoiceChip(
                            label: Text(label),
                            selected: selected,
                            onSelected: (_) => filterNotifier.selectArea(area),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: InsightsPeriod.values.map((period) {
                    return ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: ChoiceChip(
                        label: Text(period.label),
                        selected: filter.period == period,
                        onSelected: (_) => filterNotifier.selectPeriod(period),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TrendCard(summary: summary),
                const SizedBox(height: 16),
                if (weeklyRecap.hasEnoughData) ...[
                  WeeklyRecapCard(recap: weeklyRecap),
                  const SizedBox(height: 16),
                ],
                SuvaPainCalendar(
                  grid: calendarGrid,
                  now: now,
                  onPreviousMonth: () =>
                      ref.read(calendarMonthProvider.notifier).previousMonth(),
                  onNextMonth: () =>
                      ref.read(calendarMonthProvider.notifier).nextMonth(),
                ),
                const SizedBox(height: 16),
                if (commonTriggers.isNotEmpty) ...[
                  CommonTriggersCard(triggers: commonTriggers),
                  const SizedBox(height: 16),
                ],
                LastSessionCard(
                  lastSession: summary.sessionInsight.lastSession,
                  onTapSession: () {
                    final last = summary.sessionInsight.lastSession;
                    if (last == null) return;
                    if (last.routineId != null && last.routineId!.isNotEmpty) {
                      context.push('/routine/${last.routineId}');
                    } else {
                      context.push('/session/quick-reset');
                    }
                  },
                ),
                const SizedBox(height: 16),
                RoutineEffectivenessCard(
                  routines: summary.sessionInsight.averageImprovementPerRoutine,
                ),
                const SizedBox(height: 16),
                StatsRow(sessionInsight: summary.sessionInsight),
                const SizedBox(height: 16),
                _BreakRemindersSummaryCard(
                  scheduledCount: summary.breakInsight.scheduledRemindersPerWeek,
                  onOpenBreaks: () => context.go('/breaks'),
                ),
                const SizedBox(height: 16),
                HighlightsCard(highlights: summary.highlights),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    'Based on what you log in SuvaMove. This is not medical advice.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BreakRemindersSummaryCard extends StatelessWidget {
  const _BreakRemindersSummaryCard({
    required this.scheduledCount,
    required this.onOpenBreaks,
  });

  final int scheduledCount;
  final VoidCallback onOpenBreaks;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = scheduledCount == 1
        ? '1 reminder planned this week'
        : '$scheduledCount reminders planned this week';

    return SuvaCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onOpenBreaks,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              Icon(
                Icons.notifications_active_outlined,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Break reminders', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 2),
                    Text(label, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}
