import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';

/// Displays full routine details, ordered exercises with expandable
/// instructions, favourite toggle, duplicate/edit/delete, and Start session.
class RoutineDetailScreen extends ConsumerStatefulWidget {
  /// Creates a [RoutineDetailScreen] for [routineId].
  const RoutineDetailScreen({required this.routineId, super.key});

  /// Identifier of the selected routine.
  final String routineId;

  @override
  ConsumerState<RoutineDetailScreen> createState() =>
      _RoutineDetailScreenState();
}

class _RoutineDetailScreenState extends ConsumerState<RoutineDetailScreen> {
  bool? _optimisticFav;
  bool _easierMode = false;

  Future<void> _toggleFavourite(bool currentlyFav) async {
    setState(() => _optimisticFav = !currentlyFav);
    final res = await ref.read(favouriteCommandProvider.notifier).toggle(
          targetId: widget.routineId,
          targetType: 'routine',
        );
    if (!mounted) return;
    res.fold(
      onSuccess: (_) => _optimisticFav = null,
      onFailure: (failure) {
        setState(() => _optimisticFav = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      },
    );
  }

  Future<void> _duplicatePreset() async {
    final res = await ref
        .read(routineCommandProvider.notifier)
        .duplicatePreset(widget.routineId);
    if (!mounted) return;
    res.fold(
      onSuccess: (newId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Added to My routines'),
            action: SnackBarAction(
              label: 'Open',
              onPressed: () {
                if (mounted) {
                  context.push('/routine/$newId');
                }
              },
            ),
          ),
        );
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      },
    );
  }

  Future<void> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete routine?'),
        content: const Text(
          'This custom routine will be removed from your library.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final res = await ref
        .read(routineCommandProvider.notifier)
        .deleteRoutine(widget.routineId);
    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        final messenger = ScaffoldMessenger.of(context);
        final commandNotifier = ref.read(routineCommandProvider.notifier);
        context.pop();
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
            content: const Text('Routine deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                commandNotifier.restoreRoutine(widget.routineId);
              },
            ),
          ),
        );
      },
      onFailure: (failure) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final detailAsync = ref.watch(routineDetailProvider(widget.routineId));
    final favIds = ref.watch(favouriteIdsProvider);
    final isFav = _optimisticFav ?? favIds.contains(widget.routineId);
    final durationCalc = ref.watch(routineDurationCalculatorProvider);

    return detailAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('Routine')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            SkeletonLoader(height: 120),
            SizedBox(height: 16),
            SkeletonLoader(height: 84),
            SizedBox(height: 12),
            SkeletonLoader(height: 84),
          ],
        ),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Routine')),
        body: ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () => ref.invalidate(routineDetailProvider(widget.routineId)),
        ),
      ),
      data: (detail) {
        if (detail == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Routine')),
            body: EmptyState(
              icon: Icons.search_off,
              title: 'Routine not found',
              message: 'This routine may have been deleted or moved.',
              actionLabel: 'Back to routines',
              onAction: () => context.go('/routines'),
            ),
          );
        }

        final routine = detail.routine;
        final areaLabel = BodyArea.fromString(routine.targetArea).label;
        final levelLabel = Difficulty.fromString(routine.level).label;
        final discovery = ref.watch(routineDiscoveryServiceProvider);
        final scale = _easierMode ? 0.75 : 1.0;
        final scaledStepDurations = [
          for (final itemWithEx in detail.items)
            _easierMode
                ? discovery.scaleStepSeconds(
                    itemWithEx.item.durationSeconds,
                    scale,
                  )
                : itemWithEx.item.durationSeconds,
        ];
        final scaledTotalSeconds = scaledStepDurations.fold<int>(
          0,
          (sum, s) => sum + s,
        );
        final totalFormatted = durationCalc.formatDuration(scaledTotalSeconds);
        final bestForTags = discovery.bestForTags(
          targetArea: routine.targetArea,
          level: routine.level,
        );

        return Scaffold(
          appBar: AppBar(
            title: Text(routine.name),
            actions: [
              Semantics(
                label: isFav
                    ? 'Remove from favourites'
                    : 'Add to favourites',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: () => _toggleFavourite(isFav),
                  icon: Icon(
                    isFav ? Icons.favorite : Icons.favorite_border,
                    color: isFav ? SuvaTheme.coral : null,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Routine actions',
                onSelected: (value) {
                  if (value == 'duplicate') {
                    _duplicatePreset();
                  } else if (value == 'edit') {
                    context.push('/routine-builder?id=${routine.id}');
                  } else if (value == 'delete') {
                    _confirmDelete();
                  }
                },
                itemBuilder: (_) {
                  if (routine.isPreset) {
                    return const [
                      PopupMenuItem<String>(
                        value: 'duplicate',
                        child: Text('Duplicate to my routines'),
                      ),
                    ];
                  }
                  return const [
                    PopupMenuItem<String>(
                      value: 'edit',
                      child: Text('Edit'),
                    ),
                    PopupMenuItem<String>(
                      value: 'delete',
                      child: Text('Delete'),
                    ),
                  ];
                },
              ),
            ],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              SuvaCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      routine.name,
                      style: theme.textTheme.headlineSmall,
                    ),
                    if (routine.description != null &&
                        routine.description!.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        routine.description!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(label: Text(areaLabel)),
                        Chip(label: Text(levelLabel)),
                        Chip(label: Text(totalFormatted)),
                        Chip(label: Text('${detail.items.length} exercises')),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Best for',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final tag in bestForTags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              tag,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Pace for this session',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          label: const Text('Standard'),
                          selected: !_easierMode,
                          onSelected: (_) =>
                              setState(() => _easierMode = false),
                        ),
                        ChoiceChip(
                          label: const Text('Easier'),
                          selected: _easierMode,
                          onSelected: (_) =>
                              setState(() => _easierMode = true),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              for (var i = 0; i < detail.items.length; i++) ...[
                _ExerciseStepTile(
                  stepNumber: i + 1,
                  entry: detail.items[i],
                  durationText: durationCalc.formatDuration(
                    scaledStepDurations[i],
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (detail.items.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Exercise preview',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                _ExercisePreviewCarousel(
                  items: detail.items,
                  stepDurations: scaledStepDurations,
                ),
              ],
            ],
            ),
          ),
          bottomNavigationBar: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Stop if anything feels sharp.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: 'Start session',
                    icon: Icons.play_arrow_rounded,
                    onPressed: () => context.push(
                      _easierMode
                          ? '/session/${routine.id}?scale=0.75'
                          : '/session/${routine.id}',
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ExercisePreviewCarousel extends StatelessWidget {
  const _ExercisePreviewCarousel({
    required this.items,
    required this.stepDurations,
  });

  final List<RoutineItemWithExercise> items;
  final List<int> stepDurations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    final cardWidth = textScale > 1.3 ? 180.0 : 144.0;

    return Semantics(
      label: 'Exercise preview carousel',
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < items.length; i++) ...[
              SizedBox(
                width: cardWidth,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: ExerciseIllustration(
                            illustrationKey:
                                items[i].exercise?.illustrationKey ??
                                items[i].item.exerciseId,
                            exerciseName:
                                items[i].exercise?.name ??
                                items[i].item.exerciseId,
                            size: 56,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          items[i].exercise?.name ?? items[i].item.exerciseId,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Step ${i + 1} · ${stepDurations[i]}s',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _ExerciseStepTile extends StatelessWidget {
  const _ExerciseStepTile({
    required this.stepNumber,
    required this.entry,
    required this.durationText,
  });

  final int stepNumber;
  final RoutineItemWithExercise entry;
  final String durationText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final exercise = entry.exercise;
    final name = exercise?.name ?? entry.item.exerciseId;
    final illustrationKey = exercise?.illustrationKey ?? entry.item.exerciseId;

    return Card(
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        leading: ExerciseIllustration(
          illustrationKey: illustrationKey,
          exerciseName: name,
          size: 52,
        ),
        title: Text(
          '$stepNumber. $name',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(durationText),
        children: [
          if (exercise != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                exercise.instructions,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                exercise.safetyNote,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
