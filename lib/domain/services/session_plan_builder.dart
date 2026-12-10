import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/session_plan.dart';

/// Deterministic builder for [SessionPlan]s from saved routines or Quick Reset.
class SessionPlanBuilder {
  /// Creates a [SessionPlanBuilder].
  const SessionPlanBuilder();

  /// Nearest related areas used as fallback when an area has fewer than 6
  /// exercises available.
  static const Map<String, List<String>> _relatedAreas = {
    'neck': ['upperBack', 'shoulders', 'lowerBack', 'wrists', 'legs'],
    'shoulders': ['neck', 'upperBack', 'wrists', 'lowerBack', 'legs'],
    'upperBack': ['neck', 'shoulders', 'lowerBack', 'wrists', 'legs'],
    'lowerBack': ['upperBack', 'legs', 'shoulders', 'neck', 'wrists'],
    'wrists': ['shoulders', 'neck', 'upperBack', 'lowerBack', 'legs'],
    'legs': ['lowerBack', 'upperBack', 'shoulders', 'neck', 'wrists'],
  };

  /// Splits any one-sided step (`oneSideTwice` or `alternate`) into
  /// `"Left side"` and `"Right side"` halves, preserving total step count logic.
  static List<SessionStep> expandSides(List<SessionStep> steps) {
    final expanded = <SessionStep>[];
    for (final step in steps) {
      if (step.sideLabel == null &&
          (step.sidesMode == 'oneSideTwice' || step.sidesMode == 'alternate')) {
        final leftSeconds = (step.durationSeconds ~/ 2).clamp(5, 600);
        final rightSeconds =
            (step.durationSeconds - leftSeconds).clamp(5, 600);
        expanded.add(
          step.copyWith(durationSeconds: leftSeconds, sideLabel: 'Left side'),
        );
        expanded.add(
          step.copyWith(durationSeconds: rightSeconds, sideLabel: 'Right side'),
        );
      } else {
        expanded.add(step);
      }
    }
    return expanded;
  }

  /// Builds a [SessionPlan] from an existing routine and its ordered steps.
  SessionPlan fromRoutine({
    required String routineId,
    required String title,
    required String bodyArea,
    required List<SessionStep> steps,
  }) {
    return SessionPlan(
      title: title,
      bodyArea: bodyArea,
      routineId: routineId,
      steps: List<SessionStep>.unmodifiable(expandSides(steps)),
    );
  }

  /// Builds up to 60 seconds of repeated steps from [plan] for the
  /// `"Add 1 minute"` completion action.
  List<SessionStep> buildOneMinuteExtension(SessionPlan plan) {
    if (plan.steps.isEmpty) return const [];
    final extra = <SessionStep>[];
    var remaining = 60;
    var index = 0;
    while (remaining > 0) {
      final source = plan.steps[index % plan.steps.length];
      final take = source.durationSeconds <= remaining
          ? source.durationSeconds
          : remaining;
      extra.add(source.copyWith(durationSeconds: take));
      remaining -= take;
      index++;
    }
    return List<SessionStep>.unmodifiable(extra);
  }

  /// Builds an auto 3-minute (150–210 s) Quick Reset plan for [area] from
  /// [allExercises] without repeating any exercise.
  SessionPlan quickReset({
    required String area,
    required List<SessionStep> allExercises,
  }) {
    final areaOrder = <String>[
      area,
      ...(_relatedAreas[area] ?? BodyArea.values.map((e) => e.name)),
    ];

    final picked = <SessionStep>[];
    final seenIds = <String>{};

    for (final targetArea in areaOrder) {
      for (final ex in allExercises) {
        if (picked.length >= 6) break;
        if (ex.safetyNote.isNotEmpty &&
            !seenIds.contains(ex.exerciseId) &&
            _matchesArea(ex, targetArea)) {
          seenIds.add(ex.exerciseId);
          picked.add(
            SessionStep(
              exerciseId: ex.exerciseId,
              name: ex.name,
              instructions: ex.instructions,
              illustrationKey: ex.illustrationKey,
              safetyNote: ex.safetyNote,
              durationSeconds: 30,
              sidesMode: ex.sidesMode,
            ),
          );
        }
      }
      if (picked.length >= 6) break;
    }

    // If still under 6 (e.g. small fixture), pull any remaining unique exercises.
    if (picked.length < 6) {
      for (final ex in allExercises) {
        if (picked.length >= 6) break;
        if (!seenIds.contains(ex.exerciseId)) {
          seenIds.add(ex.exerciseId);
          picked.add(
            SessionStep(
              exerciseId: ex.exerciseId,
              name: ex.name,
              instructions: ex.instructions,
              illustrationKey: ex.illustrationKey,
              safetyNote: ex.safetyNote,
              durationSeconds: 30,
              sidesMode: ex.sidesMode,
            ),
          );
        }
      }
    }

    final areaLabel = BodyArea.fromString(area).label;
    return SessionPlan(
      title: 'Quick Reset · $areaLabel',
      bodyArea: area,
      routineId: null,
      steps: List<SessionStep>.unmodifiable(expandSides(picked)),
    );
  }

  bool _matchesArea(SessionStep step, String targetArea) {
    // Exercise IDs are prefixed or tagged; callers pass area-tagged steps or
    // we match by illustrationKey/exerciseId prefix as fallback.
    final normalized = targetArea.toLowerCase();
    final snake = normalized == 'upperback'
        ? 'upper_back'
        : normalized == 'lowerback'
            ? 'lower_back'
            : normalized;
    return step.exerciseId.toLowerCase().startsWith(snake);
  }
}
