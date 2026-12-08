import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/routine_draft.dart';
import 'package:suvamove/domain/services/routine_draft_validator.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Filter state for the exercise picker sheet.
class ExercisePickerFilterState {
  /// Creates an [ExercisePickerFilterState].
  const ExercisePickerFilterState({
    this.searchQuery = '',
    this.bodyArea,
  });

  /// Search text matching exercise name or area.
  final String searchQuery;

  /// Selected [BodyArea.name], or `null` for all areas.
  final String? bodyArea;

  /// Returns a copy with updated fields.
  ExercisePickerFilterState copyWith({
    String? searchQuery,
    String? bodyArea,
    bool clearArea = false,
  }) {
    return ExercisePickerFilterState(
      searchQuery: searchQuery ?? this.searchQuery,
      bodyArea: clearArea ? null : (bodyArea ?? this.bodyArea),
    );
  }
}

/// Pure filtering helper for [ExercisesTableData] lists.
List<ExercisesTableData> filterExercises(
  List<ExercisesTableData> all,
  String query,
  String? bodyArea,
) {
  final q = query.trim().toLowerCase();
  return all.where((e) {
    if (bodyArea != null && bodyArea.isNotEmpty && e.bodyArea != bodyArea) {
      return false;
    }
    if (q.isNotEmpty) {
      final nameMatch = e.name.toLowerCase().contains(q);
      final areaLabel = BodyArea.fromString(e.bodyArea).label.toLowerCase();
      final areaMatch =
          e.bodyArea.toLowerCase().contains(q) || areaLabel.contains(q);
      if (!nameMatch && !areaMatch) return false;
    }
    return true;
  }).toList();
}

/// Notifier managing search and area filters in the exercise picker.
class ExercisePickerFilterNotifier extends Notifier<ExercisePickerFilterState> {
  @override
  ExercisePickerFilterState build() => const ExercisePickerFilterState();

  /// Updates search query.
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  /// Sets target body area (`null` for All).
  void setBodyArea(String? area) {
    state = state.copyWith(bodyArea: area, clearArea: area == null);
  }

  /// Resets picker filters.
  void reset() {
    state = const ExercisePickerFilterState();
  }
}

/// Provides [ExercisePickerFilterNotifier].
final exercisePickerFilterProvider =
    NotifierProvider<ExercisePickerFilterNotifier, ExercisePickerFilterState>(
  ExercisePickerFilterNotifier.new,
);

/// Streams all seeded exercises from [ExerciseRepository].
final allExercisesProvider = StreamProvider<List<ExercisesTableData>>((ref) {
  return ref.watch(exerciseRepositoryProvider).watchAll();
});

/// Combines [allExercisesProvider] and [exercisePickerFilterProvider].
final exercisePickerProvider =
    Provider<AsyncValue<List<ExercisesTableData>>>((ref) {
  final allAsync = ref.watch(allExercisesProvider);
  final filter = ref.watch(exercisePickerFilterProvider);
  return allAsync.whenData(
    (all) => filterExercises(all, filter.searchQuery, filter.bodyArea),
  );
});

/// Save lifecycle status for [RoutineBuilderNotifier].
enum RoutineBuilderSaveStatus { idle, saving, success, failure }

/// Immutable state exposed by [RoutineBuilderNotifier].
class RoutineBuilderState {
  /// Creates a [RoutineBuilderState].
  const RoutineBuilderState({
    required this.draft,
    required this.original,
    this.existingUserRoutineNames = const [],
    this.touchedFields = const {},
    this.submitted = false,
    this.validationErrors = const {},
    this.saveStatus = RoutineBuilderSaveStatus.idle,
    this.saveError,
    this.savedRoutineId,
    this.notFound = false,
    this.isPresetNotAllowed = false,
    this.presetRoutineId,
  });

  /// Current editable draft.
  final RoutineDraft draft;

  /// Initial snapshot used to compute [isDirty].
  final RoutineDraft original;

  /// Existing user routine names (excluding the edited routine) for uniqueness.
  final List<String> existingUserRoutineNames;

  /// Fields touched by the user so far.
  final Set<String> touchedFields;

  /// Whether a save attempt has been made.
  final bool submitted;

  /// Current validation errors keyed by field name.
  final Map<String, String> validationErrors;

  /// Save operation status.
  final RoutineBuilderSaveStatus saveStatus;

  /// Typed failure from the latest save/delete attempt, if any.
  final AppFailure? saveError;

  /// Saved routine ID on success.
  final String? savedRoutineId;

  /// `true` when editing a routine ID that does not exist.
  final bool notFound;

  /// `true` when attempting to edit a built-in preset routine.
  final bool isPresetNotAllowed;

  /// Preset ID when [isPresetNotAllowed] is `true`.
  final String? presetRoutineId;

  /// Whether the draft differs from [original].
  bool get isDirty => draft != original;

  /// Whether all validation rules currently pass.
  bool get isValid => validationErrors.isEmpty;

  /// Returns the error for [field] only after it is touched or [submitted].
  String? errorFor(String field) {
    if (!submitted && !touchedFields.contains(field)) return null;
    return validationErrors[field];
  }

  /// Returns a copy with updated fields.
  RoutineBuilderState copyWith({
    RoutineDraft? draft,
    RoutineDraft? original,
    List<String>? existingUserRoutineNames,
    Set<String>? touchedFields,
    bool? submitted,
    Map<String, String>? validationErrors,
    RoutineBuilderSaveStatus? saveStatus,
    AppFailure? saveError,
    bool clearSaveError = false,
    String? savedRoutineId,
    bool? notFound,
    bool? isPresetNotAllowed,
    String? presetRoutineId,
  }) {
    return RoutineBuilderState(
      draft: draft ?? this.draft,
      original: original ?? this.original,
      existingUserRoutineNames:
          existingUserRoutineNames ?? this.existingUserRoutineNames,
      touchedFields: touchedFields ?? this.touchedFields,
      submitted: submitted ?? this.submitted,
      validationErrors: validationErrors ?? this.validationErrors,
      saveStatus: saveStatus ?? this.saveStatus,
      saveError: clearSaveError ? null : (saveError ?? this.saveError),
      savedRoutineId: savedRoutineId ?? this.savedRoutineId,
      notFound: notFound ?? this.notFound,
      isPresetNotAllowed: isPresetNotAllowed ?? this.isPresetNotAllowed,
      presetRoutineId: presetRoutineId ?? this.presetRoutineId,
    );
  }
}

/// Auto-disposed ViewModel managing routine creation and editing.
/// Keyed by routine ID, or `'new'` for create mode.
class RoutineBuilderNotifier extends AsyncNotifier<RoutineBuilderState> {
  /// Creates a [RoutineBuilderNotifier] for [routineKey].
  RoutineBuilderNotifier(this.routineKey);

  /// Routine ID or `'new'`.
  final String routineKey;

  static const RoutineDraftValidator _validator = RoutineDraftValidator();
  int _keyCounter = 0;

  bool get _isEdit => routineKey != 'new' && routineKey.isNotEmpty;

  String _nextLocalKey() => 'item_${_keyCounter++}';

  @override
  Future<RoutineBuilderState> build() async {
    final repo = ref.read(routineRepositoryProvider);
    final allRoutines = await repo.watchAll().first;
    final userNames = allRoutines
        .where((r) => !r.isPreset && r.id != routineKey)
        .map((r) => r.name)
        .toList();

    if (!_isEdit) {
      const emptyDraft = RoutineDraft(
        name: '',
        targetArea: 'neck',
        level: 'beginner',
        description: '',
        items: [],
      );
      return RoutineBuilderState(
        draft: emptyDraft,
        original: emptyDraft,
        existingUserRoutineNames: userNames,
        validationErrors: _validator.validate(
          emptyDraft,
          existingUserRoutineNames: userNames,
        ),
      );
    }

    final detail = await repo.watchById(routineKey).first;
    if (detail == null) {
      const emptyDraft = RoutineDraft(
        name: '',
        targetArea: 'neck',
        level: 'beginner',
        description: '',
        items: [],
      );
      return const RoutineBuilderState(
        draft: emptyDraft,
        original: emptyDraft,
        notFound: true,
      );
    }

    if (detail.routine.isPreset) {
      const emptyDraft = RoutineDraft(
        name: '',
        targetArea: 'neck',
        level: 'beginner',
        description: '',
        items: [],
      );
      return RoutineBuilderState(
        draft: emptyDraft,
        original: emptyDraft,
        isPresetNotAllowed: true,
        presetRoutineId: detail.routine.id,
      );
    }

    final items = detail.items
        .map(
          (e) => DraftItem(
            exerciseId: e.item.exerciseId,
            name: e.exercise?.name ?? e.item.exerciseId,
            illustrationKey: e.exercise?.illustrationKey ?? e.item.exerciseId,
            durationSeconds: e.item.durationSeconds,
            localKey: _nextLocalKey(),
          ),
        )
        .toList();

    final loaded = RoutineDraft(
      name: detail.routine.name,
      targetArea: detail.routine.targetArea,
      level: detail.routine.level,
      description: detail.routine.description ?? '',
      items: items,
    );

    return RoutineBuilderState(
      draft: loaded,
      original: loaded,
      existingUserRoutineNames: userNames,
      validationErrors: _validator.validate(
        loaded,
        existingUserRoutineNames: userNames,
      ),
    );
  }

  void _updateDraft(RoutineDraft nextDraft, {String? touchField}) {
    final current = state.asData?.value;
    if (current == null) return;
    final touched = touchField == null
        ? current.touchedFields
        : {...current.touchedFields, touchField};
    final errors = _validator.validate(
      nextDraft,
      existingUserRoutineNames: current.existingUserRoutineNames,
    );
    state = AsyncData(
      current.copyWith(
        draft: nextDraft,
        touchedFields: touched,
        validationErrors: errors,
        clearSaveError: true,
        saveStatus: RoutineBuilderSaveStatus.idle,
      ),
    );
  }

  /// Updates the routine name.
  void setName(String name) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.copyWith(name: name), touchField: 'name');
  }

  /// Updates the target body area.
  void setTargetArea(String area) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(
      current.draft.copyWith(targetArea: area),
      touchField: 'targetArea',
    );
  }

  /// Updates the difficulty level.
  void setLevel(String level) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.copyWith(level: level), touchField: 'level');
  }

  /// Updates the description.
  void setDescription(String description) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(
      current.draft.copyWith(description: description),
      touchField: 'description',
    );
  }

  /// Appends selected exercises to the draft.
  void addExercises(List<ExercisesTableData> exercises) {
    final current = state.asData?.value;
    if (current == null) return;
    var nextDraft = current.draft;
    for (final ex in exercises) {
      if (!nextDraft.canAddMore) break;
      nextDraft = nextDraft.addItem(
        DraftItem(
          exerciseId: ex.id,
          name: ex.name,
          illustrationKey: ex.illustrationKey,
          durationSeconds: ex.durationSeconds,
          localKey: _nextLocalKey(),
        ),
      );
    }
    _updateDraft(nextDraft, touchField: 'items');
  }

  /// Inserts [item] at [index] (used by Undo after removing an exercise).
  void insertItemAt(int index, DraftItem item) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(
      current.draft.insertItem(index, item),
      touchField: 'items',
    );
  }

  /// Removes the item matching [localKey].
  void removeItem(String localKey) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.removeItem(localKey), touchField: 'items');
  }

  /// Reorders an item from [oldIndex] to [newIndex].
  void reorder(int oldIndex, int newIndex) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.reorder(oldIndex, newIndex), touchField: 'items');
  }

  /// Moves item at [index] up one position.
  void moveUp(int index) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.moveUp(index), touchField: 'items');
  }

  /// Moves item at [index] down one position.
  void moveDown(int index) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(current.draft.moveDown(index), touchField: 'items');
  }

  /// Updates the duration in seconds for the item matching [localKey].
  void updateDuration(String localKey, int seconds) {
    final current = state.asData?.value;
    if (current == null) return;
    _updateDraft(
      current.draft.updateDuration(localKey, seconds),
      touchField: 'items',
    );
  }

  /// Validates and persists the draft through [RoutineRepository].
  Future<Result<String>> save() async {
    final current = state.asData?.value;
    if (current == null) {
      return const Failure(UnknownFailure(message: 'Builder not ready.'));
    }

    final errors = _validator.validate(
      current.draft,
      existingUserRoutineNames: current.existingUserRoutineNames,
    );
    if (errors.isNotEmpty) {
      state = AsyncData(
        current.copyWith(
          submitted: true,
          validationErrors: errors,
        ),
      );
      return Failure(ValidationFailure(fieldErrors: errors));
    }

    state = AsyncData(
      current.copyWith(
        submitted: true,
        saveStatus: RoutineBuilderSaveStatus.saving,
        clearSaveError: true,
      ),
    );

    final repo = ref.read(routineRepositoryProvider);
    final itemsInput = current.draft.items
        .map(
          (i) => RoutineItemInput(
            exerciseId: i.exerciseId,
            durationSeconds: i.durationSeconds,
          ),
        )
        .toList();

    if (_isEdit) {
      final res = await repo.update(
        id: routineKey,
        name: current.draft.name,
        targetArea: current.draft.targetArea,
        level: current.draft.level,
        description: current.draft.description,
        items: itemsInput,
      );
      return res.fold(
        onSuccess: (_) {
          state = AsyncData(
            state.asData!.value.copyWith(
              saveStatus: RoutineBuilderSaveStatus.success,
              savedRoutineId: routineKey,
            ),
          );
          return Success(routineKey);
        },
        onFailure: (failure) {
          state = AsyncData(
            state.asData!.value.copyWith(
              saveStatus: RoutineBuilderSaveStatus.failure,
              saveError: failure,
            ),
          );
          return Failure(failure);
        },
      );
    } else {
      final res = await repo.create(
        name: current.draft.name,
        targetArea: current.draft.targetArea,
        level: current.draft.level,
        description: current.draft.description,
        items: itemsInput,
      );
      return res.fold(
        onSuccess: (newId) {
          state = AsyncData(
            state.asData!.value.copyWith(
              saveStatus: RoutineBuilderSaveStatus.success,
              savedRoutineId: newId,
            ),
          );
          return Success(newId);
        },
        onFailure: (failure) {
          state = AsyncData(
            state.asData!.value.copyWith(
              saveStatus: RoutineBuilderSaveStatus.failure,
              saveError: failure,
            ),
          );
          return Failure(failure);
        },
      );
    }
  }

  /// Soft-deletes the routine being edited.
  Future<Result<void>> deleteRoutine() async {
    if (!_isEdit) {
      return const Failure(NotFoundFailure());
    }
    return ref.read(routineCommandProvider.notifier).deleteRoutine(routineKey);
  }

  /// Duplicates the preset routine into a new user routine.
  Future<Result<String>> duplicatePreset() async {
    final presetId = state.asData?.value.presetRoutineId;
    if (presetId == null) return const Failure(NotFoundFailure());
    return ref.read(routineCommandProvider.notifier).duplicatePreset(presetId);
  }
}

/// Auto-disposed family provider for [RoutineBuilderNotifier].
final routineBuilderProvider = AsyncNotifierProvider.autoDispose
    .family<RoutineBuilderNotifier, RoutineBuilderState, String>(
  RoutineBuilderNotifier.new,
);
