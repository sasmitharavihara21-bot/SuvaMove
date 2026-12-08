import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/providers/routine_builder_providers.dart';

/// Opens the multi-select exercise picker modal bottom sheet.
Future<List<ExercisesTableData>?> showExercisePickerSheet(
  BuildContext context, {
  required Set<String> existingExerciseIds,
}) {
  return showModalBottomSheet<List<ExercisesTableData>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _ExercisePickerSheet(
      existingExerciseIds: existingExerciseIds,
    ),
  );
}

class _ExercisePickerSheet extends ConsumerStatefulWidget {
  const _ExercisePickerSheet({required this.existingExerciseIds});

  final Set<String> existingExerciseIds;

  @override
  ConsumerState<_ExercisePickerSheet> createState() =>
      _ExercisePickerSheetState();
}

class _ExercisePickerSheetState extends ConsumerState<_ExercisePickerSheet> {
  final _searchController = TextEditingController();
  final List<ExercisesTableData> _selected = [];

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(exercisePickerFilterProvider.notifier).reset(),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isSelected(String id) => _selected.any((e) => e.id == id);

  void _toggleSelection(ExercisesTableData ex) {
    setState(() {
      if (_isSelected(ex.id)) {
        _selected.removeWhere((e) => e.id == ex.id);
      } else {
        _selected.add(ex);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filter = ref.watch(exercisePickerFilterProvider);
    final exercisesAsync = ref.watch(exercisePickerProvider);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add exercises', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(
                hintText: 'Search exercises...',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (q) => ref
                  .read(exercisePickerFilterProvider.notifier)
                  .setSearchQuery(q),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All'),
                    selected: filter.bodyArea == null,
                    onSelected: (_) => ref
                        .read(exercisePickerFilterProvider.notifier)
                        .setBodyArea(null),
                  ),
                  const SizedBox(width: 8),
                  for (final area in BodyArea.values) ...[
                    ChoiceChip(
                      label: Text(area.label),
                      selected: filter.bodyArea == area.name,
                      onSelected: (_) => ref
                          .read(exercisePickerFilterProvider.notifier)
                          .setBodyArea(area.name),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: exercisesAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (err, _) => ErrorView(
                  failure: err is AppFailure ? err : const UnknownFailure(),
                  onRetry: () => ref.invalidate(allExercisesProvider),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return const Center(
                      child: Text('No exercises match your search.'),
                    );
                  }
                  return ListView.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final ex = items[index];
                      final selected = _isSelected(ex.id);
                      final alreadyAdded =
                          widget.existingExerciseIds.contains(ex.id);
                      final areaLabel = BodyArea.fromString(ex.bodyArea).label;

                      return CheckboxListTile(
                        value: selected,
                        onChanged: (_) => _toggleSelection(ex),
                        secondary: ExerciseIllustration(
                          illustrationKey: ex.illustrationKey,
                          exerciseName: ex.name,
                          size: 48,
                        ),
                        title: Row(
                          children: [
                            Expanded(child: Text(ex.name)),
                            if (alreadyAdded)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Added',
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text('$areaLabel · ${ex.durationSeconds} s'),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: _selected.isEmpty
                  ? 'Add (0)'
                  : 'Add (${_selected.length})',
              onPressed: _selected.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(
                        List<ExercisesTableData>.unmodifiable(_selected),
                      ),
            ),
          ],
        ),
      ),
    );
  }
}
