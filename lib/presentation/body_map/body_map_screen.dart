import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_body_map/body_map_paths.dart';
import 'package:suvamove/core/widgets/suva_body_map/suva_body_map.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/safety_service.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/body_map_providers.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';

/// Interactive Body Map tab showing latest discomfort per zone, safety
/// advisories, and a personalised routine suggestion.
class BodyMapScreen extends ConsumerWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  Map<BodyMapZone, int> _mapZones(Map<String, PainEntry> latestByArea) {
    final result = <BodyMapZone, int>{};
    for (final zone in BodyMapZone.values) {
      final entry = latestByArea[zone.libraryArea.name];
      if (entry != null) {
        result[zone] = entry.painLevel;
      }
    }
    return result;
  }

  PainEntry? _findTodaysEntryForZone(
    List<PainEntry> entries,
    BodyMapZone zone,
    DateTime now,
  ) {
    final localNow = now.toLocal();
    final areaName = zone.libraryArea.name;
    for (final entry in entries) {
      if (entry.bodyArea != areaName) continue;
      final localLogged = entry.loggedAt.toLocal();
      if (localLogged.year == localNow.year &&
          localLogged.month == localNow.month &&
          localLogged.day == localNow.day) {
        return entry;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mapState = ref.watch(bodyMapViewModelProvider);
    final latestAsync = ref.watch(latestPainPerAreaProvider);
    final entriesAsync = ref.watch(painEntriesProvider);
    final advisory = ref.watch(safetyAdvisoryProvider);
    final dismissedToday =
        ref.watch(safetyDismissedProvider).asData?.value ?? false;
    final suggestion = ref.watch(homeSuggestionProvider);
    final suggestedDetail =
        ref.watch(routineDetailProvider(suggestion.routineId)).asData?.value;

    return Semantics(
      label: 'Body map screen',
      child: latestAsync.when(
        loading: () => ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            SkeletonLoader(height: 64),
            SizedBox(height: 16),
            SkeletonLoader(height: 320),
            SizedBox(height: 16),
            SkeletonLoader(height: 110),
          ],
        ),
        error: (error, _) => ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () {
            ref.invalidate(painEntriesProvider);
            ref.invalidate(latestPainPerAreaProvider);
          },
        ),
        data: (latestMap) {
          final painByZone = _mapZones(latestMap);
          final allEntries = entriesAsync.asData?.value ?? const <PainEntry>[];

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(painEntriesProvider);
              ref.invalidate(latestPainPerAreaProvider);
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Where does it hurt?',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap an area to log how it feels.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // TODO(prompt-15): Move Logout to ProfileScreen.
                    PopupMenuButton<String>(
                      tooltip: 'More options',
                      onSelected: (value) {
                        if (value == 'logout') {
                          ref.read(authViewModelProvider.notifier).logout();
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem<String>(
                          value: 'logout',
                          child: Text('Log out'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (advisory != null && !dismissedToday) ...[
                  _SafetyAdvisoryBanner(
                    advisory: advisory,
                    onDismiss: () => ref
                        .read(safetyDismissedProvider.notifier)
                        .dismissForToday(),
                  ),
                  const SizedBox(height: 16),
                ],
                Center(
                  child: Wrap(
                    spacing: 8,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: ChoiceChip(
                          label: const Text('Front'),
                          selected: mapState.view == BodyView.front,
                          onSelected: (_) => ref
                              .read(bodyMapViewModelProvider.notifier)
                              .setView(BodyView.front),
                        ),
                      ),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: ChoiceChip(
                          label: const Text('Back'),
                          selected: mapState.view == BodyView.back,
                          onSelected: (_) => ref
                              .read(bodyMapViewModelProvider.notifier)
                              .setView(BodyView.back),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SuvaCard(
                  child: Column(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 260),
                        child: SuvaBodyMap(
                          view: mapState.view,
                          painByZone: painByZone,
                          selectedZone: mapState.selectedZone,
                          onZoneTap: (zone) {
                            ref
                                .read(bodyMapViewModelProvider.notifier)
                                .selectZone(zone);
                            final existingToday = _findTodaysEntryForZone(
                              allEntries,
                              zone,
                              ref.read(clockProvider)(),
                            );
                            showLogPainSheet(
                              context,
                              zone: zone,
                              existingEntry: existingToday,
                            );
                          },
                        ),
                      ),
                      if (latestMap.isEmpty) ...[
                        const SizedBox(height: 12),
                        Text(
                          'Tap the body to log your first check-in',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SuvaCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _suggestedHeader(
                                routineName: suggestedDetail?.routine.name ??
                                    'Suggested routine',
                                durationSeconds:
                                    suggestedDetail?.totalDurationSeconds ?? 0,
                                calc: ref.read(routineDurationCalculatorProvider),
                              ),
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.go('/routines'),
                            child: const Text('View all'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        suggestion.reason,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 14),
                      PrimaryButton(
                        label: 'Start',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () =>
                            context.push('/session/${suggestion.routineId}'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Pain history',
                  icon: Icons.history,
                  onPressed: () => context.push('/pain-history'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _suggestedHeader({
    required String routineName,
    required int durationSeconds,
    required dynamic calc,
  }) {
    if (durationSeconds > 0) {
      final formatted = calc.formatDuration(durationSeconds) as String;
      return '$routineName · Suggested for you · $formatted';
    }
    return '$routineName · Suggested for you';
  }
}

class _SafetyAdvisoryBanner extends StatelessWidget {
  const _SafetyAdvisoryBanner({
    required this.advisory,
    required this.onDismiss,
  });

  final SafetyAdvisory advisory;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: painColors.moderate.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: painColors.moderate.withValues(alpha: 0.7),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.info_outline,
                  color: theme.colorScheme.onSurface,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    advisory.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              advisory.message,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: onDismiss,
                child: const Text('Dismiss for today'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
