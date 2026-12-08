/// A single exercise step inside a guided [SessionPlan].
class SessionStep {
  /// Creates a [SessionStep].
  const SessionStep({
    required this.exerciseId,
    required this.name,
    required this.instructions,
    required this.illustrationKey,
    required this.safetyNote,
    required this.durationSeconds,
  });

  /// Referenced exercise ID.
  final String exerciseId;

  /// Exercise display name.
  final String name;

  /// Step-by-step movement instructions.
  final String instructions;

  /// Illustration asset key.
  final String illustrationKey;

  /// General safety guidance for this movement.
  final String safetyNote;

  /// Planned duration in seconds.
  final int durationSeconds;
}

/// Ordered mobility sequence executed by [SessionMachine].
class SessionPlan {
  /// Creates a [SessionPlan].
  const SessionPlan({
    required this.title,
    required this.bodyArea,
    required this.routineId,
    required this.steps,
  });

  /// Display title (e.g. `"Neck release"` or `"Quick Reset · Neck"`).
  final String title;

  /// Target [BodyArea.name].
  final String bodyArea;

  /// Source routine ID, or `null` for an auto-generated Quick Reset.
  final String? routineId;

  /// Ordered steps in this session.
  final List<SessionStep> steps;

  /// Total planned exercise duration in seconds.
  int get totalDurationSeconds =>
      steps.fold(0, (sum, step) => sum + step.durationSeconds);
}
