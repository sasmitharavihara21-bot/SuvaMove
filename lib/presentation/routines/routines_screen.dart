import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/theme/suva_tokens.dart';
import 'package:suvamove/core/widgets/animated_list_item.dart';
import 'package:suvamove/core/widgets/empty_state_illustration.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/routine_discovery_service.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';

/// Alias matching the architecture naming.
typedef RoutineLibraryScreen = RoutinesScreen;

/// Routine library tab displaying preset and user-created routines with
/// debounced search, area chips, filter sheet, and favourite toggles.
class RoutinesScreen extends ConsumerStatefulWidget {
  /// Creates a [RoutinesScreen].
  const RoutinesScreen({super.key});

  @override
  ConsumerState<RoutinesScreen> createState() => _RoutinesScreenState();
}

class _RoutinesScreenState extends ConsumerState<RoutinesScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;
  final Map<String, bool> _optimisticFavourites = {};

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) {
        ref.read(routineLibraryFilterProvider.notifier).setSearchQuery(value);
      }
    });
  }

  Future<void> _toggleFavourite(String routineId, bool currentlyFav) async {
    AppHaptics.selection();
    setState(() => _optimisticFavourites[routineId] = !currentlyFav);
    final res = await ref
        .read(favouriteCommandProvider.notifier)
        .toggle(targetId: routineId, targetType: 'routine');
    if (!mounted) return;
    res.fold(
      onSuccess: (nowFav) {
        if (mounted) {
          setState(() => _optimisticFavourites[routineId] = nowFav);
        }
      },
      onFailure: (failure) {
        setState(() => _optimisticFavourites.remove(routineId));
        showSuvaErrorSnackBar(context, failure.message);
      },
    );
  }

  Future<void> _openFiltersSheet() async {
    final current = ref.read(routineLibraryFilterProvider);
    var bucket = current.durationBucket;
    var level = current.level;
    var favOnly = current.favouritesOnly;
    var sortOrder = current.sortOrder;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final theme = Theme.of(context);
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Filters',
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setSheetState(() {
                              bucket = RoutineDurationBucket.all;
                              level = null;
                              favOnly = false;
                              sortOrder = RoutineSortOrder.recommended;
                            });
                          },
                          child: const Text('Clear all'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text('Sort by', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: RoutineSortOrder.values.map((s) {
                        return ChoiceChip(
                          label: Text(s.label),
                          selected: sortOrder == s,
                          onSelected: (_) =>
                              setSheetState(() => sortOrder = s),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text('Duration', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: RoutineDurationBucket.values.map((b) {
                        return ChoiceChip(
                          label: Text(b.label),
                          selected: bucket == b,
                          onSelected: (_) => setSheetState(() => bucket = b),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    Text('Level', style: theme.textTheme.titleSmall),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('All'),
                          selected: level == null,
                          onSelected: (_) => setSheetState(() => level = null),
                        ),
                        for (final d in Difficulty.values)
                          ChoiceChip(
                            label: Text(d.label),
                            selected: level == d.name,
                            onSelected: (_) =>
                                setSheetState(() => level = d.name),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Favourites only'),
                      value: favOnly,
                      onChanged: (v) => setSheetState(() => favOnly = v),
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Apply filters',
                      onPressed: () {
                        ref
                            .read(routineLibraryFilterProvider.notifier)
                            .applySheetFilters(
                              durationBucket: bucket,
                              level: level,
                              favouritesOnly: favOnly,
                              sortOrder: sortOrder,
                            );
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(favouritesProvider('routine'), (_, _) {
      if (_optimisticFavourites.isNotEmpty) {
        setState(_optimisticFavourites.clear);
      }
    });

    final theme = Theme.of(context);
    final filter = ref.watch(routineLibraryFilterProvider);
    final summariesAsync = ref.watch(routineSummariesProvider);
    final filteredAsync = ref.watch(filteredRoutinesProvider);
    final favouriteIds = ref.watch(favouriteIdsProvider);
    final durationCalc = ref.watch(routineDurationCalculatorProvider);
    final forYou = ref.watch(forYouRoutineProvider);
    final recentRoutines = ref.watch(recentRoutinesProvider);
    final doneTodayIds = ref.watch(doneTodayRoutineIdsProvider);

    return Semantics(
      label: 'Routines library screen',
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search neck, back, wrists…',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            onPressed: () {
                              _debounce?.cancel();
                              _searchController.clear();
                              ref
                                  .read(routineLibraryFilterProvider.notifier)
                                  .setSearchQuery('');
                              setState(() {});
                            },
                            icon: const Icon(Icons.clear),
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    setState(() {});
                    _onSearchChanged(value);
                  },
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: filter.targetArea == null,
                        onSelected: (_) => ref
                            .read(routineLibraryFilterProvider.notifier)
                            .setTargetArea(null),
                      ),
                      const SizedBox(width: 8),
                      for (final area in BodyArea.values) ...[
                        ChoiceChip(
                          label: Text(area.label),
                          selected: filter.targetArea == area.name,
                          onSelected: (_) => ref
                              .read(routineLibraryFilterProvider.notifier)
                              .setTargetArea(area.name),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final qt in RoutineQuickTimeFilter.values) ...[
                        ChoiceChip(
                          key: ValueKey('quick_time_${qt.name}'),
                          label: Text(qt.label),
                          selected: filter.quickTimeFilter == qt,
                          onSelected: (selected) => ref
                              .read(routineLibraryFilterProvider.notifier)
                              .setQuickTime(selected ? qt : null),
                        ),
                        const SizedBox(width: 8),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ActionChip(
                      avatar: const Icon(Icons.tune, size: 18),
                      label: Text(
                        filter.activeFilterCount > 0
                            ? 'Filters (${filter.activeFilterCount})'
                            : 'Filters',
                      ),
                      onPressed: _openFiltersSheet,
                    ),
                    if (filter.hasAnyFilter)
                      TextButton(
                        onPressed: () {
                          _debounce?.cancel();
                          _searchController.clear();
                          ref
                              .read(routineLibraryFilterProvider.notifier)
                              .clearAll();
                          setState(() {});
                        },
                        child: const Text('Clear all'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: RoutineLibraryTab.values.map((t) {
                        return ChoiceChip(
                          label: Text(t.label),
                          selected: filter.tab == t,
                          onSelected: (_) => ref
                              .read(routineLibraryFilterProvider.notifier)
                              .setTab(t),
                        );
                      }).toList(),
                    ),
                    if (filter.tab == RoutineLibraryTab.myRoutines)
                      FilledButton.icon(
                        onPressed: () => context.push('/routine-builder'),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('New routine'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: filteredAsync.when(
              loading: () => ListView(
                padding: const EdgeInsets.all(16),
                children: const [
                  SkeletonLoader(height: 100),
                  SizedBox(height: 12),
                  SkeletonLoader(height: 100),
                  SizedBox(height: 12),
                  SkeletonLoader(height: 100),
                ],
              ),
              error: (error, _) => ErrorView(
                failure: error is AppFailure ? error : const UnknownFailure(),
                onRetry: () => ref.invalidate(routineSummariesProvider),
              ),
              data: (items) {
                final allInTab =
                    (summariesAsync.asData?.value ?? const <RoutineSummary>[])
                        .where(
                          (s) => filter.tab == RoutineLibraryTab.presets
                              ? s.routine.isPreset
                              : !s.routine.isPreset,
                        )
                        .toList();

                if (allInTab.isEmpty &&
                    filter.tab == RoutineLibraryTab.myRoutines) {
                  return EmptyState(
                    icon: Icons.self_improvement,
                    illustration: EmptyIllustrationKind.noRoutines,
                    title: 'Build your first routine',
                    message: 'Combine your favourite exercises into a personalised daily flow.',
                    actionLabel: 'New routine',
                    onAction: () => context.push('/routine-builder'),
                  );
                }

                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.search_off,
                    title: 'No matching routines',
                    message:
                        'Try adjusting your search or clearing active filters.',
                    actionLabel: 'Clear filters',
                    onAction: () {
                      _debounce?.cancel();
                      _searchController.clear();
                      ref
                          .read(routineLibraryFilterProvider.notifier)
                          .clearAll();
                      setState(() {});
                    },
                  );
                }

                final showDiscoveryRows =
                    !filter.hasAnyFilter &&
                    filter.tab == RoutineLibraryTab.presets;
                final headerItems = <Widget>[
                  if (showDiscoveryRows && forYou != null)
                    _ForYouSection(
                      summary: forYou.summary,
                      reason: forYou.reason,
                      durationLabel: durationCalc.formatDuration(
                        forYou.summary.totalDurationSeconds,
                      ),
                      isDoneToday: doneTodayIds.contains(
                        forYou.summary.routine.id,
                      ),
                      onTap: () => context.push(
                        '/routine/${forYou.summary.routine.id}',
                      ),
                    ),
                  if (showDiscoveryRows && recentRoutines.isNotEmpty)
                    _RecentlyUsedSection(
                      routines: recentRoutines,
                      doneTodayIds: doneTodayIds,
                      formatDuration: durationCalc.formatDuration,
                      onTapRoutine: (id) => context.push('/routine/$id'),
                    ),
                ];

                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  itemCount: headerItems.length + items.length,
                  itemBuilder: (context, index) {
                    if (index < headerItems.length) {
                      return headerItems[index];
                    }
                    final summary = items[index - headerItems.length];
                    final routine = summary.routine;
                    final isFav =
                        _optimisticFavourites[routine.id] ??
                        favouriteIds.contains(routine.id);
                    final isDoneToday = doneTodayIds.contains(routine.id);
                    final areaLabel = BodyArea.fromString(routine.targetArea)
                        .label;
                    final levelLabel = Difficulty.fromString(routine.level)
                        .label;
                    final durationLabel = durationCalc.formatDuration(
                      summary.totalDurationSeconds,
                    );

                    return AnimatedListItem(
                      key: ValueKey('routine_item_${routine.id}'),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(24),
                            onTap: () => context.push('/routine/${routine.id}'),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  ExerciseIllustration(
                                    illustrationKey:
                                        summary.firstIllustrationKey ??
                                        'neck_chin_tuck',
                                    exerciseName: routine.name,
                                    size: 68,
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Wrap(
                                              spacing: 6,
                                              runSpacing: 4,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                Text(
                                                  routine.name,
                                                  style: theme
                                                      .textTheme
                                                      .titleMedium
                                                      ?.copyWith(
                                                        fontWeight:
                                                            FontWeight.w800,
                                                      ),
                                                ),
                                                if (!routine.isPreset)
                                                  _RoutineBadge(
                                                    label: 'Custom',
                                                    backgroundColor: theme
                                                        .colorScheme
                                                        .secondaryContainer,
                                                    foregroundColor: theme
                                                        .colorScheme
                                                        .onSecondaryContainer,
                                                  ),
                                                if (isDoneToday)
                                                  _RoutineBadge(
                                                    label: 'Done today',
                                                    icon: Icons
                                                        .check_circle_outline,
                                                    backgroundColor: theme
                                                        .colorScheme
                                                        .primaryContainer,
                                                    foregroundColor: theme
                                                        .colorScheme
                                                        .onPrimaryContainer,
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '$areaLabel · $durationLabel · $levelLabel',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              )
                                              .tabular,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${summary.exerciseCount} exercises',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              )
                                              .tabular,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Semantics(
                                    container: true,
                                    excludeSemantics: true,
                                    label: isFav
                                        ? 'Remove from favourites'
                                        : 'Add to favourites',
                                    button: true,
                                    child: IconButton(
                                      constraints: const BoxConstraints(
                                        minWidth: 48,
                                        minHeight: 48,
                                      ),
                                      onPressed: () =>
                                          _toggleFavourite(routine.id, isFav),
                                      icon: Icon(
                                        isFav
                                            ? Icons.favorite
                                            : Icons.favorite_border,
                                        color: isFav
                                            ? SuvaTheme.coral
                                            : theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _RoutineBadge extends StatelessWidget {
  const _RoutineBadge({
    required this.label,
    required this.backgroundColor,
    this.foregroundColor,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color? foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fg = foregroundColor ?? theme.colorScheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForYouSection extends StatelessWidget {
  const _ForYouSection({
    required this.summary,
    required this.reason,
    required this.durationLabel,
    required this.isDoneToday,
    required this.onTap,
  });

  final RoutineSummary summary;
  final String reason;
  final String durationLabel;
  final bool isDoneToday;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final areaLabel = BodyArea.fromString(summary.routine.targetArea).label;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'For you',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Card(
            color: theme.colorScheme.primaryContainer.withValues(alpha: 0.45),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    ExerciseIllustration(
                      illustrationKey:
                          summary.firstIllustrationKey ?? 'neck_chin_tuck',
                      exerciseName: summary.routine.name,
                      size: 56,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                summary.routine.name,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (isDoneToday)
                                _RoutineBadge(
                                  label: 'Done today',
                                  icon: Icons.check_circle_outline,
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            reason,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '$durationLabel · $areaLabel',
                            style: theme.textTheme.labelSmall
                                ?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                )
                                .tabular,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentlyUsedSection extends StatelessWidget {
  const _RecentlyUsedSection({
    required this.routines,
    required this.doneTodayIds,
    required this.formatDuration,
    required this.onTapRoutine,
  });

  final List<RoutineSummary> routines;
  final Set<String> doneTodayIds;
  final String Function(int seconds) formatDuration;
  final ValueChanged<String> onTapRoutine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final cardWidth = textScale > 1.3 ? 260.0 : 172.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recently used',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final summary in routines) ...[
                  SizedBox(
                    width: cardWidth,
                    child: Card(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => onTapRoutine(summary.routine.id),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                summary.routine.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${formatDuration(summary.totalDurationSeconds)} · ${BodyArea.fromString(summary.routine.targetArea).label}',
                                style: theme.textTheme.labelSmall
                                    ?.copyWith(
                                      color:
                                          theme.colorScheme.onSurfaceVariant,
                                    )
                                    .tabular,
                              ),
                              if (doneTodayIds.contains(summary.routine.id)) ...[
                                const SizedBox(height: 6),
                                _RoutineBadge(
                                  label: 'Done today',
                                  icon: Icons.check_circle_outline,
                                  backgroundColor:
                                      theme.colorScheme.primaryContainer,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
