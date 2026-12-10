import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/animated_list_item.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_sync_chip.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart' as sync_col;
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/presentation/breaks/break_schedule_form.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';

/// Movement Break Planner screen (`/breaks` tab).
class BreaksScreen extends ConsumerWidget {
  /// Creates a [BreaksScreen].
  const BreaksScreen({super.key});

  Future<void> _requestPermissionWithDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final current = ref.read(notificationPermissionProvider).asData?.value;
    if (current == NotificationPermissionStatus.granted) return;

    final allow = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Allow break reminders?'),
        content: const Text(
          'SuvaMove uses local notifications to remind you when it is time for a short movement break. Nothing is sent over the network.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Allow'),
          ),
        ],
      ),
    );
    if (allow == true && context.mounted) {
      await ref.read(notificationPermissionProvider.notifier).request();
    }
  }

  Future<void> _toggleSchedule(
    BuildContext context,
    WidgetRef ref,
    BreakSchedule schedule,
    bool enabled,
    bool hadNoEnabledBefore,
  ) async {
    AppHaptics.selection();
    final res = await ref
        .read(breakCommandProvider.notifier)
        .setEnabled(schedule.id, enabled);
    if (!context.mounted) return;
    res.fold(
      onSuccess: (_) async {
        if (enabled && hadNoEnabledBefore) {
          await _requestPermissionWithDialog(context, ref);
        }
      },
      onFailure: (f) {
        showSuvaErrorSnackBar(context, f.message);
      },
    );
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    BreakSchedule schedule,
  ) async {
    final res = await ref
        .read(breakCommandProvider.notifier)
        .softDelete(schedule.id);
    if (!context.mounted) return;
    res.fold(
      onSuccess: (_) {
        showUndoSnackBar(
          context,
          message: 'Deleted "${schedule.label}"',
          onUndo: () =>
              ref.read(breakCommandProvider.notifier).restore(schedule.id),
        );
      },
      onFailure: (f) {
        showSuvaErrorSnackBar(context, f.message);
      },
    );
  }

  Future<void> _sendDebugTestNotification(
    BuildContext context,
    WidgetRef ref,
  ) async {
    await ref.read(notificationPermissionProvider.notifier).request();
    final res = await ref
        .read(notificationServiceProvider)
        .scheduleDebugTestNotification();
    if (!context.mounted) return;
    res.fold(
      onSuccess: (_) => ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Test notification scheduled for 10 seconds from now.'),
        ),
      ),
      onFailure: (f) => ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(f.message)),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plannerAsync = ref.watch(breakPlannerProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Breaks')),
      body: plannerAsync.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            SkeletonLoader(height: 120),
            SizedBox(height: 16),
            SkeletonLoader(height: 88),
            SizedBox(height: 12),
            SkeletonLoader(height: 88),
          ],
        ),
        error: (error, _) => ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () => ref.invalidate(breaksProvider),
        ),
        data: (state) {
          final hasAnyEnabled = state.schedules.any((s) => s.enabled);

          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
            children: [
              _NextBreakCard(
                state: state,
                onSkipToday: () => ref
                    .read(skippedBreakDaysProvider.notifier)
                    .skipToday(state.now),
              ),
              if (state.permissionStatus ==
                  NotificationPermissionStatus.denied) ...[
                const SizedBox(height: 14),
                _PermissionBanner(
                  onAllow: () => ref
                      .read(notificationPermissionProvider.notifier)
                      .request(),
                  onOpenSettings: () => ref
                      .read(notificationPermissionProvider.notifier)
                      .openSettings(),
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Schedules',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (state.schedules.isEmpty)
                EmptyState(
                  icon: Icons.notifications_active_outlined,
                  illustration: EmptyIllustrationKind.noBreaks,
                  title: 'Plan your first break',
                  message:
                      'Set gentle reminders during work, study, or driving to stretch and reset.',
                  actionLabel: 'New schedule',
                  onAction: () => showBreakScheduleForm(
                    context,
                    onFirstScheduleEnabled: () =>
                        _requestPermissionWithDialog(context, ref),
                  ),
                )
              else
                ...state.schedules.map(
                  (schedule) => AnimatedListItem(
                    key: ValueKey('break_anim_${schedule.id}'),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ScheduleCard(
                        schedule: schedule,
                        routineName: schedule.routineId != null
                            ? state.routineNamesById[schedule.routineId!]
                            : null,
                        onTap: () => showBreakScheduleForm(
                          context,
                          existing: schedule,
                          onDeleted: () {
                            showUndoSnackBar(
                              context,
                              message: 'Deleted "${schedule.label}"',
                              onUndo: () => ref
                                  .read(breakCommandProvider.notifier)
                                  .restore(schedule.id),
                            );
                          },
                        ),
                        onToggle: (enabled) => _toggleSchedule(
                          context,
                          ref,
                          schedule,
                          enabled,
                          !hasAnyEnabled,
                        ),
                        onDelete: () => _deleteWithUndo(context, ref, schedule),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              PrimaryButton(
                label: 'New schedule',
                icon: Icons.add,
                onPressed: () => showBreakScheduleForm(
                  context,
                  onFirstScheduleEnabled: () =>
                      _requestPermissionWithDialog(context, ref),
                ),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Send test notification in 10 seconds',
                  icon: Icons.notifications_outlined,
                  onPressed: () => _sendDebugTestNotification(context, ref),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _NextBreakCard extends StatelessWidget {
  const _NextBreakCard({
    required this.state,
    required this.onSkipToday,
  });

  final BreakPlannerViewState state;
  final VoidCallback onSkipToday;

  String _formatCountdown(Duration diff) {
    final totalMinutes = diff.inMinutes;
    if (totalMinutes <= 0) return 'Next break in < 1 min';
    if (totalMinutes < 60) return 'Next break in $totalMinutes min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (mins == 0) return 'Next break in $hours hr';
    return 'Next break in $hours hr $mins min';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = state.nextBreak;
    final hasNext = next != null;

    return Semantics(
      button: hasNext,
      label: hasNext
          ? 'Next break card, tap to start ${state.nextBreakRoutineName ?? 'Quick Reset'}'
          : 'No breaks planned',
      child: Material(
        color: SuvaTheme.navy,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: hasNext
              ? () {
                  final target = next.routineId ?? 'quick-reset';
                  context.push('/session/$target');
                }
              : null,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasNext
                      ? _formatCountdown(next.scheduledAt.difference(state.now))
                      : 'No breaks planned',
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ).tabular,
                ),
                const SizedBox(height: 6),
                Text(
                  hasNext
                      ? (state.nextBreakRoutineName != null
                          ? '${state.nextBreakRoutineName} · 2 min (${next.label})'
                          : 'Take a 2-minute stretch break · ${next.label}')
                      : 'Enable a schedule below or add a new one to start reminders.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                if (state.skippedToday) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Skipped for today · schedule unchanged',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (hasNext) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Start now',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      if (!state.skippedToday)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                            foregroundColor: Colors.white70,
                          ),
                          onPressed: onSkipToday,
                          child: const Text('Skip today'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  const _PermissionBanner({
    required this.onAllow,
    required this.onOpenSettings,
  });

  final VoidCallback onAllow;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SuvaCard(
      color: theme.colorScheme.errorContainer.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_off_outlined,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Reminders are off - allow notifications to get break alerts',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onAllow,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Allow'),
              ),
              OutlinedButton(
                onPressed: onOpenSettings,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                ),
                child: const Text('Open settings'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScheduleCard extends StatelessWidget {
  const _ScheduleCard({
    required this.schedule,
    required this.routineName,
    required this.onTap,
    required this.onToggle,
    required this.onDelete,
  });

  final BreakSchedule schedule;
  final String? routineName;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  SyncStatus _toSyncStatus(BreakSchedule s) {
    if (s.syncStatus == sync_col.SyncStatus.synced.value) {
      return const SyncStatus.synced(null);
    }
    if (s.syncStatus == sync_col.SyncStatus.failed.value) {
      return SyncStatus.error(
        UnknownFailure(
          message: s.lastError ?? 'Sync failed',
        ),
      );
    }
    return const SyncStatus.pending(1);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary =
        'Every ${schedule.intervalMinutes} min · ${BreakScheduler.formatMinuteOfDay(schedule.startMinuteOfDay)}–${BreakScheduler.formatMinuteOfDay(schedule.endMinuteOfDay)} · ${BreakScheduler.formatDaysMask(schedule.daysMask)}';

    return Dismissible(
      key: ValueKey('break_${schedule.id}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onDelete(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Icon(
          Icons.delete_outline,
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
      child: SuvaCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        schedule.label,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Semantics(
                      label: 'Enable ${schedule.label}',
                      toggled: schedule.enabled,
                      child: SizedBox(
                        height: 48,
                        child: Switch(
                          value: schedule.enabled,
                          onChanged: onToggle,
                        ),
                      ),
                    ),
                    Semantics(
                      label: 'More actions for ${schedule.label}',
                      button: true,
                      child: PopupMenuButton<String>(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        onSelected: (value) {
                          if (value == 'edit') {
                            onTap();
                          } else if (value == 'delete') {
                            onDelete();
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(summary, style: theme.textTheme.bodyMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      routineName ?? 'Quick Reset',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SuvaSyncChip(status: _toSyncStatus(schedule)),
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
