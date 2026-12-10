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
    this.sidesMode = 'both',
    this.sideLabel,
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

  /// Symmetry mode (`both`, `oneSideTwice`, or `alternate`).
  final String sidesMode;

  /// Optional side label (`Left side` or `Right side`) when split.
  final String? sideLabel;

  /// Returns a copy with overridden fields.
  SessionStep copyWith({
    int? durationSeconds,
    String? sideLabel,
    bool clearSideLabel = false,
  }) {
    return SessionStep(
      exerciseId: exerciseId,
      name: name,
      instructions: instructions,
      illustrationKey: illustrationKey,
      safetyNote: safetyNote,
      durationSeconds: durationSeconds ?? this.durationSeconds,
      sidesMode: sidesMode,
      sideLabel: clearSideLabel ? null : (sideLabel ?? this.sideLabel),
    );
  }

  /// First sentence or line of [instructions] for concise voice guidance.
  String get firstInstruction {
    final trimmed = instructions.trim();
    if (trimmed.isEmpty) return '';
    final firstLine = trimmed.split('\n').first.trim();
    final dotIdx = firstLine.indexOf('.');
    if (dotIdx > 0 && dotIdx < firstLine.length - 1) {
      return firstLine.substring(0, dotIdx + 1).trim();
    }
    return firstLine;
  }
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
