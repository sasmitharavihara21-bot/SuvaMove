import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/domain/models/routine_draft.dart';

/// Pure-Dart validator for [RoutineDraft] returning a `field -> message` map.
class RoutineDraftValidator {
  /// Creates a [RoutineDraftValidator].
  const RoutineDraftValidator();

  /// Maximum description length in characters.
  static const int maxDescriptionLength = 200;

  /// Validates [draft] against all builder rules, including case-insensitive
  /// uniqueness against [existingUserRoutineNames].
  Map<String, String> validate(
    RoutineDraft draft, {
    required Iterable<String> existingUserRoutineNames,
  }) {
    final errors = <String, String>{};

    final nameErr = Validators.routineName(draft.name);
    if (nameErr != null) {
      errors['name'] = nameErr;
    } else {
      final normalized = draft.name.trim().toLowerCase();
      final isDuplicate = existingUserRoutineNames.any(
        (existing) => existing.trim().toLowerCase() == normalized,
      );
      if (isDuplicate) {
        errors['name'] = 'You already have a routine with this name.';
      }
    }

    final areaErr =
        Validators.requiredField(draft.targetArea, fieldName: 'Target area');
    if (areaErr != null) {
      errors['targetArea'] = areaErr;
    }

    final levelErr =
        Validators.requiredField(draft.level, fieldName: 'Level');
    if (levelErr != null) {
      errors['level'] = levelErr;
    }

    if (draft.description.trim().length > maxDescriptionLength) {
      errors['description'] =
          'Description must be $maxDescriptionLength characters or fewer.';
    }

    if (draft.items.isEmpty) {
      errors['items'] = 'Add at least one exercise to the routine.';
    } else if (draft.items.length > RoutineDraft.maxItems) {
      errors['items'] =
          'A routine can include at most ${RoutineDraft.maxItems} exercises.';
    } else {
      for (final item in draft.items) {
        final durErr = Validators.exerciseDuration(item.durationSeconds);
        if (durErr != null) {
          errors['items'] = durErr;
          break;
        }
      }
      if (!errors.containsKey('items') &&
          draft.totalSeconds > RoutineDraft.maxTotalSeconds) {
        errors['items'] = 'Total routine duration cannot exceed 60 minutes.';
      }
    }

    return errors;
  }
}
