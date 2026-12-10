import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/widgets/exercise_illustration.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/success_check.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/routine_draft.dart';
import 'package:suvamove/presentation/routines/builder/exercise_picker_sheet.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/routine_builder_providers.dart';

/// Create or edit screen for user-owned custom routines.
class RoutineBuilderScreen extends ConsumerStatefulWidget {
  /// Creates a [RoutineBuilderScreen]. When [routineId] is `null`, opens in
  /// create mode; otherwise opens in edit mode.
  const RoutineBuilderScreen({this.routineId, super.key});

  /// Routine ID being edited, or `null` for a new routine.
  final String? routineId;

  @override
  ConsumerState<RoutineBuilderScreen> createState() =>
      _RoutineBuilderScreenState();
}

class _RoutineBuilderScreenState extends ConsumerState<RoutineBuilderScreen> {
  static const List<({String id, String label})> _areaOptions = [
    (id: 'neck', label: 'Neck'),
    (id: 'shoulders', label: 'Shoulders'),
    (id: 'upperBack', label: 'Upper back'),
    (id: 'lowerBack', label: 'Lower back'),
    (id: 'wrists', label: 'Wrists'),
    (id: 'legs', label: 'Legs'),
    (id: 'fullBody', label: 'Full body'),
  ];

  final _nameController = TextEditingController();
  final _descController = TextEditingController();
  bool _controllersSeeded = false;
  bool _savingInFlight = false;

  String get _providerKey =>
      (widget.routineId != null && widget.routineId!.isNotEmpty)
      ? widget.routineId!
      : 'new';

  bool get _isEdit => _providerKey != 'new';

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    super.dispose();
  }

  Future<bool> _confirmDiscard() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('Your unsaved changes will be lost.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _handleBack(bool isDirty) async {
    if (!isDirty) {
      if (context.canPop()) context.pop();
      return;
    }
    final discard = await _confirmDiscard();
    if (discard && mounted && context.canPop()) {
      context.pop();
    }
  }

  Future<void> _pickExercises(RoutineBuilderState state) async {
    final existingIds = state.draft.items.map((e) => e.exerciseId).toSet();
    final selected = await showExercisePickerSheet(
      context,
      existingExerciseIds: existingIds,
    );
    if (selected != null && selected.isNotEmpty && mounted) {
      ref
          .read(routineBuilderProvider(_providerKey).notifier)
          .addExercises(selected);
    }
  }

  Future<void> _editDurationDialog(DraftItem item) async {
    final controller = TextEditingController(
      text: item.durationSeconds.toString(),
    );
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Duration for ${item.name}'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Seconds (5–600)',
              errorText: errorText,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = int.tryParse(controller.text.trim());
                if (parsed == null || parsed < 5 || parsed > 600) {
                  setDialogState(
                    () => errorText = 'Enter a number between 5 and 600.',
                  );
                  return;
                }
                ref
                    .read(routineBuilderProvider(_providerKey).notifier)
                    .updateDuration(item.localKey, parsed);
                Navigator.of(dialogContext).pop();
              },
              child: const Text('Set'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _save() async {
    if (_savingInFlight) return;
    setState(() => _savingInFlight = true);
    var navigated = false;
    try {
      final res = await ref
          .read(routineBuilderProvider(_providerKey).notifier)
          .save();
      if (!mounted) return;
      res.fold(
        onSuccess: (savedId) {
          navigated = true;
          showSuvaSuccessSnackBar(context, 'Routine saved');
          if (_isEdit) {
            if (context.canPop()) context.pop();
          } else {
            context.pushReplacement('/routine/$savedId');
          }
        },
        onFailure: (_) {
          AppHaptics.warning();
        },
      );
    } finally {
      if (mounted && !navigated) {
        setState(() => _savingInFlight = false);
      }
    }
  }

  Future<void> _confirmAndDelete() async {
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

    final commandNotifier = ref.read(routineCommandProvider.notifier);
    final res = await ref
        .read(routineBuilderProvider(_providerKey).notifier)
        .deleteRoutine();
    if (!mounted) return;

    res.fold(
      onSuccess: (_) {
        final messenger = ScaffoldMessenger.of(context);
        if (context.canPop()) context.pop();
        messenger.showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 6),
            behavior: SnackBarBehavior.floating,
            content: const Text('Routine deleted'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => commandNotifier.restoreRoutine(_providerKey),
            ),
          ),
        );
      },
      onFailure: (failure) {
        showSuvaErrorSnackBar(context, failure.message);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final builderAsync = ref.watch(routineBuilderProvider(_providerKey));

    return builderAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit routine' : 'New routine')),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: const [
            SkeletonLoader(height: 72),
            SizedBox(height: 16),
            SkeletonLoader(height: 120),
          ],
        ),
      ),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: Text(_isEdit ? 'Edit routine' : 'New routine')),
        body: ErrorView(
          failure: error is AppFailure ? error : const UnknownFailure(),
          onRetry: () => ref.invalidate(routineBuilderProvider(_providerKey)),
        ),
      ),
      data: (state) {
        if (state.notFound) {
          return Scaffold(
            appBar: AppBar(title: const Text('Edit routine')),
            body: EmptyState(
              icon: Icons.search_off,
              title: 'Routine not found',
              message: 'This routine may have been deleted.',
              actionLabel: 'Back',
              onAction: () =>
                  context.canPop() ? context.pop() : context.go('/routines'),
            ),
          );
        }

        if (state.isPresetNotAllowed) {
          return Scaffold(
            appBar: AppBar(title: const Text('Built-in preset')),
            body: EmptyState(
              icon: Icons.lock_outline,
              title: 'Presets cannot be edited',
              message: 'Duplicate this preset to your routines to customise exercises and durations.',
              actionLabel: 'Duplicate to my routines',
              onAction: () async {
                final res = await ref
                    .read(routineBuilderProvider(_providerKey).notifier)
                    .duplicatePreset();
                if (!context.mounted) return;
                res.fold(
                  onSuccess: (newId) =>
                      context.pushReplacement('/routine-builder?id=$newId'),
                  onFailure: (f) =>
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(f.message))),
                );
              },
            ),
          );
        }

        if (!_controllersSeeded) {
          _nameController.text = state.draft.name;
          _descController.text = state.draft.description;
          _controllersSeeded = true;
        }

        final notifier = ref.read(
          routineBuilderProvider(_providerKey).notifier,
        );
        final isSaving = state.saveStatus == RoutineBuilderSaveStatus.saving;

        return PopScope(
          canPop: !state.isDirty,
          onPopInvokedWithResult: (didPop, _) async {
            if (!didPop && state.isDirty) {
              final discard = await _confirmDiscard();
              if (discard && context.mounted && context.canPop()) {
                context.pop();
              }
            }
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(_isEdit ? 'Edit routine' : 'New routine'),
              leading: Semantics(
                label: 'Back',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  onPressed: isSaving ? null : () => _handleBack(state.isDirty),
                  icon: const Icon(Icons.close),
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: TextButton(
                    onPressed: (!state.isValid || isSaving) ? null : _save,
                    child: isSaving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save'),
                  ),
                ),
              ],
            ),
            body: SafeArea(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  20,
                  12,
                  20,
                  24 + MediaQuery.viewInsetsOf(context).bottom,
                ),
                children: [
                  if (state.saveError != null) ...[
                    Semantics(
                      liveRegion: true,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.error.withValues(
                            alpha: 0.12,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: theme.colorScheme.error),
                        ),
                        child: Text(
                          state.saveError!.message,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SuvaTextField(
                    label: 'Routine name',
                    controller: _nameController,
                    enabled: !isSaving,
                    hintText: 'e.g. Morning Neck Reset',
                    errorText: state.errorFor('name'),
                    onChanged: notifier.setName,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '${state.draft.name.length}/40',
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Target area', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _areaOptions.map((opt) {
                      return ChoiceChip(
                        label: Text(opt.label),
                        selected: state.draft.targetArea == opt.id,
                        onSelected: isSaving
                            ? null
                            : (_) => notifier.setTargetArea(opt.id),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),
                  Text('Level', style: theme.textTheme.titleSmall),
                  const SizedBox(height: 8),
                  SuvaChipGroup<Difficulty>(
                    items: Difficulty.values,
                    selected: {Difficulty.fromString(state.draft.level)},
                    labelBuilder: (d) => d.label,
                    onToggle: (d) {
                      if (!isSaving) notifier.setLevel(d.name);
                    },
                  ),
                  const SizedBox(height: 16),
                  SuvaTextField(
                    label: 'Description (optional)',
                    controller: _descController,
                    enabled: !isSaving,
                    maxLines: 3,
                    hintText: 'Short note about when to use this routine',
                    errorText: state.errorFor('description'),
                    onChanged: notifier.setDescription,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Exercises',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        '${state.draft.formattedDuration} · ${state.draft.items.length} exercises',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (state.errorFor('items') != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      state.errorFor('items')!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (state.draft.items.isEmpty)
                    SuvaCard(
                      child: Column(
                        children: [
                          const Text('Add your first exercise'),
                          const SizedBox(height: 12),
                          SecondaryButton(
                            label: 'Add exercise',
                            icon: Icons.add,
                            onPressed: isSaving
                                ? null
                                : () => _pickExercises(state),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    ReorderableListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      buildDefaultDragHandles: false,
                      itemCount: state.draft.items.length,
                      onReorderItem: (oldIndex, newIndex) => notifier.reorder(
                        oldIndex,
                        newIndex > oldIndex ? newIndex + 1 : newIndex,
                      ),
                      itemBuilder: (context, index) {
                        final item = state.draft.items[index];
                        return Padding(
                          key: ValueKey(item.localKey),
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Semantics(
                            customSemanticsActions: {
                              if (index > 0)
                                const CustomSemanticsAction(
                                  label: 'Move up',
                                ): () =>
                                    notifier.moveUp(index),
                              if (index < state.draft.items.length - 1)
                                const CustomSemanticsAction(
                                  label: 'Move down',
                                ): () =>
                                    notifier.moveDown(index),
                            },
                            child: Card(
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        ReorderableDragStartListener(
                                          index: index,
                                          child: Semantics(
                                            label: 'Reorder ${item.name}',
                                            child: const SizedBox(
                                              width: 48,
                                              height: 48,
                                              child: Icon(Icons.drag_handle),
                                            ),
                                          ),
                                        ),
                                        ExerciseIllustration(
                                          illustrationKey: item.illustrationKey,
                                          exerciseName: item.name,
                                          size: 48,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            item.name,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w800,
                                                ),
                                          ),
                                        ),
                                        PopupMenuButton<String>(
                                          tooltip: 'Item options',
                                          onSelected: (action) {
                                            if (action == 'up') {
                                              notifier.moveUp(index);
                                            } else if (action == 'down') {
                                              notifier.moveDown(index);
                                            }
                                          },
                                          itemBuilder: (_) => [
                                            if (index > 0)
                                              const PopupMenuItem<String>(
                                                value: 'up',
                                                child: Text('Move up'),
                                              ),
                                            if (index <
                                                state.draft.items.length - 1)
                                              const PopupMenuItem<String>(
                                                value: 'down',
                                                child: Text('Move down'),
                                              ),
                                          ],
                                        ),
                                        Semantics(
                                          label: 'Remove ${item.name}',
                                          button: true,
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            onPressed: isSaving
                                                ? null
                                                : () {
                                                    notifier.removeItem(
                                                      item.localKey,
                                                    );
                                                    showUndoSnackBar(
                                                      context,
                                                      message:
                                                          'Removed ${item.name}',
                                                      onUndo: () =>
                                                          notifier.insertItemAt(
                                                            index,
                                                            item,
                                                          ),
                                                    );
                                                  },
                                            icon: const Icon(
                                              Icons.delete_outline,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        Semantics(
                                          label: 'Decrease duration',
                                          button: true,
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            onPressed:
                                                !isSaving &&
                                                    item.durationSeconds > 5
                                                ? () => notifier.updateDuration(
                                                    item.localKey,
                                                    (item.durationSeconds - 5)
                                                        .clamp(5, 600),
                                                  )
                                                : null,
                                            icon: const Icon(
                                              Icons.remove_circle_outline,
                                            ),
                                          ),
                                        ),
                                        TextButton(
                                          onPressed: isSaving
                                              ? null
                                              : () => _editDurationDialog(item),
                                          child: Text(
                                            '${item.durationSeconds} s',
                                          ),
                                        ),
                                        Semantics(
                                          label: 'Increase duration',
                                          button: true,
                                          child: IconButton(
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            onPressed:
                                                !isSaving &&
                                                    item.durationSeconds < 600
                                                ? () => notifier.updateDuration(
                                                    item.localKey,
                                                    (item.durationSeconds + 5)
                                                        .clamp(5, 600),
                                                  )
                                                : null,
                                            icon: const Icon(
                                              Icons.add_circle_outline,
                                            ),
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
                      },
                    ),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Add exercise',
                      icon: Icons.add,
                      onPressed: isSaving || !state.draft.canAddMore
                          ? null
                          : () => _pickExercises(state),
                    ),
                  ],
                  if (_isEdit) ...[
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: isSaving ? null : _confirmAndDelete,
                      child: Text(
                        'Delete routine',
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
