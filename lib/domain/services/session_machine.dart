import 'package:suvamove/domain/models/session_plan.dart';

/// Lifecycle phases of a guided mobility session.
enum SessionPhase {
  idle,
  preCheck,
  running,
  resting,
  paused,
  completed,
  cancelled,
}

/// Immutable state snapshot managed by [SessionMachine].
class SessionMachineState {
  /// Creates a [SessionMachineState].
  const SessionMachineState({
    required this.phase,
    required this.plan,
    this.currentStepIndex = 0,
    this.remainingDuration = Duration.zero,
    this.painBefore = 5,
    this.painAfter,
    this.completedSteps = 0,
    this.elapsedTotal = Duration.zero,
    this.skippedExerciseIds = const [],
  });

  /// Current state-machine phase.
  final SessionPhase phase;

  /// Active session plan.
  final SessionPlan plan;

  /// Zero-based index of the active or upcoming step.
  final int currentStepIndex;

  /// Remaining time in the current exercise or rest gap.
  final Duration remainingDuration;

  /// Pre-session pain rating (0–10).
  final int painBefore;

  /// Post-session pain rating (0–10), if recorded.
  final int? painAfter;

  /// Number of exercises completed so far.
  final int completedSteps;

  /// Total active exercise time elapsed.
  final Duration elapsedTotal;

  /// Ordered unique IDs of exercises skipped due to discomfort/pain.
  final List<String> skippedExerciseIds;

  /// Whole seconds remaining (rounded up for display).
  int get remainingSeconds =>
      remainingDuration <= Duration.zero
          ? 0
          : (remainingDuration.inMilliseconds / 1000).ceil();

  /// Active [SessionStep], or `null` if the plan has no steps.
  SessionStep? get currentStep =>
      (currentStepIndex >= 0 && currentStepIndex < plan.steps.length)
          ? plan.steps[currentStepIndex]
          : null;

  /// Upcoming [SessionStep], or `null` if on the last step.
  SessionStep? get nextStep =>
      (currentStepIndex + 1 < plan.steps.length)
          ? plan.steps[currentStepIndex + 1]
          : null;

  /// Returns a copy with updated fields.
  SessionMachineState copyWith({
    SessionPhase? phase,
    SessionPlan? plan,
    int? currentStepIndex,
    Duration? remainingDuration,
    int? painBefore,
    int? painAfter,
    int? completedSteps,
    Duration? elapsedTotal,
    List<String>? skippedExerciseIds,
  }) {
    return SessionMachineState(
      phase: phase ?? this.phase,
      plan: plan ?? this.plan,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      remainingDuration: remainingDuration ?? this.remainingDuration,
      painBefore: painBefore ?? this.painBefore,
      painAfter: painAfter ?? this.painAfter,
      completedSteps: completedSteps ?? this.completedSteps,
      elapsedTotal: elapsedTotal ?? this.elapsedTotal,
      skippedExerciseIds: skippedExerciseIds ?? this.skippedExerciseIds,
    );
  }
}

/// Pure, deterministic state machine for guided mobility sessions.
class SessionMachine {
  /// Creates a [SessionMachine].
  const SessionMachine();

  /// Rest gap between exercises ("Get ready").
  static const Duration restDuration = Duration(seconds: 3);

  /// Loads [plan] into [SessionPhase.preCheck].
  SessionMachineState load(SessionPlan plan, {int defaultPain = 5}) {
    return SessionMachineState(
      phase: SessionPhase.preCheck,
      plan: plan,
      currentStepIndex: 0,
      remainingDuration: plan.steps.isEmpty
          ? Duration.zero
          : Duration(seconds: plan.steps.first.durationSeconds),
      painBefore: defaultPain.clamp(0, 10),
    );
  }

  /// Begins the session from [SessionPhase.preCheck] with [painBefore].
  SessionMachineState begin(SessionMachineState state, int painBefore) {
    if (state.plan.steps.isEmpty) {
      return state.copyWith(
        phase: SessionPhase.completed,
        painBefore: painBefore.clamp(0, 10),
        remainingDuration: Duration.zero,
      );
    }
    return state.copyWith(
      phase: SessionPhase.running,
      currentStepIndex: 0,
      painBefore: painBefore.clamp(0, 10),
      completedSteps: 0,
      elapsedTotal: Duration.zero,
      remainingDuration:
          Duration(seconds: state.plan.steps.first.durationSeconds),
    );
  }

  /// Advances the active timer by [elapsed] (no-op unless `running` or `resting`).
  SessionMachineState tick(SessionMachineState state, Duration elapsed) {
    if (elapsed <= Duration.zero) return state;
    if (state.phase != SessionPhase.running &&
        state.phase != SessionPhase.resting) {
      return state;
    }

    final remaining = state.remainingDuration - elapsed;

    if (state.phase == SessionPhase.running) {
      final nextElapsedTotal = state.elapsedTotal + elapsed;
      if (remaining > Duration.zero) {
        return state.copyWith(
          remainingDuration: remaining,
          elapsedTotal: nextElapsedTotal,
        );
      }

      final nextCompleted = state.completedSteps + 1;
      if (state.currentStepIndex + 1 < state.plan.steps.length) {
        final current = state.currentStep;
        final upcoming = state.plan.steps[state.currentStepIndex + 1];
        // Midpoint of a one-sided exercise: switch sides directly without rest.
        if (current != null &&
            upcoming.exerciseId == current.exerciseId &&
            upcoming.sideLabel == 'Right side') {
          return state.copyWith(
            phase: SessionPhase.running,
            currentStepIndex: state.currentStepIndex + 1,
            completedSteps: nextCompleted,
            elapsedTotal: nextElapsedTotal,
            remainingDuration: Duration(seconds: upcoming.durationSeconds),
          );
        }
        return state.copyWith(
          phase: SessionPhase.resting,
          completedSteps: nextCompleted,
          elapsedTotal: nextElapsedTotal,
          remainingDuration: restDuration,
        );
      }

      return state.copyWith(
        phase: SessionPhase.completed,
        completedSteps: nextCompleted,
        elapsedTotal: nextElapsedTotal,
        remainingDuration: Duration.zero,
        painAfter: state.painAfter ?? state.painBefore,
      );
    }

    // SessionPhase.resting
    if (remaining > Duration.zero) {
      return state.copyWith(remainingDuration: remaining);
    }

    final nextIndex = state.currentStepIndex + 1;
    if (nextIndex >= state.plan.steps.length) {
      return state.copyWith(
        phase: SessionPhase.completed,
        remainingDuration: Duration.zero,
        painAfter: state.painAfter ?? state.painBefore,
      );
    }

    return state.copyWith(
      phase: SessionPhase.running,
      currentStepIndex: nextIndex,
      remainingDuration: Duration(
        seconds: state.plan.steps[nextIndex].durationSeconds,
      ),
    );
  }

  /// Pauses an active `running` or `resting` session without losing remaining time.
  SessionMachineState pause(SessionMachineState state) {
    if (state.phase == SessionPhase.running ||
        state.phase == SessionPhase.resting) {
      return state.copyWith(phase: SessionPhase.paused);
    }
    return state;
  }

  /// Resumes from `paused` into `running`.
  SessionMachineState resume(SessionMachineState state) {
    if (state.phase == SessionPhase.paused) {
      return state.copyWith(phase: SessionPhase.running);
    }
    return state;
  }

  /// Skips to the next exercise, or completes the session if on the last step.
  SessionMachineState skipNext(SessionMachineState state) {
    if (state.phase == SessionPhase.completed ||
        state.phase == SessionPhase.cancelled) {
      return state;
    }
    final nextIndex = state.currentStepIndex + 1;
    if (nextIndex >= state.plan.steps.length) {
      return state.copyWith(
        phase: SessionPhase.completed,
        remainingDuration: Duration.zero,
        painAfter: state.painAfter ?? state.painBefore,
      );
    }
    return state.copyWith(
      phase: SessionPhase.running,
      currentStepIndex: nextIndex,
      remainingDuration: Duration(
        seconds: state.plan.steps[nextIndex].durationSeconds,
      ),
    );
  }

  /// Skips the current step because it felt uncomfortable/painful, recording
  /// its exercise ID without counting it as completed.
  SessionMachineState skipPainful(SessionMachineState state) {
    if (state.phase == SessionPhase.completed ||
        state.phase == SessionPhase.cancelled) {
      return state;
    }
    final current = state.currentStep;
    final nextSkipped = current == null ||
            state.skippedExerciseIds.contains(current.exerciseId)
        ? state.skippedExerciseIds
        : [...state.skippedExerciseIds, current.exerciseId];
    final nextIndex = state.currentStepIndex + 1;
    if (nextIndex >= state.plan.steps.length) {
      return state.copyWith(
        phase: SessionPhase.completed,
        remainingDuration: Duration.zero,
        painAfter: state.painAfter ?? state.painBefore,
        skippedExerciseIds: nextSkipped,
      );
    }
    return state.copyWith(
      phase: SessionPhase.running,
      currentStepIndex: nextIndex,
      remainingDuration: Duration(
        seconds: state.plan.steps[nextIndex].durationSeconds,
      ),
      skippedExerciseIds: nextSkipped,
    );
  }

  /// Extends a completed session with [extraSteps] (for "Add 1 minute").
  SessionMachineState extendByOneMinute(
    SessionMachineState state,
    List<SessionStep> extraSteps,
  ) {
    if (extraSteps.isEmpty) return state;
    final startIndex = state.plan.steps.length;
    final updatedPlan = SessionPlan(
      title: state.plan.title,
      bodyArea: state.plan.bodyArea,
      routineId: state.plan.routineId,
      steps: List<SessionStep>.unmodifiable([
        ...state.plan.steps,
        ...extraSteps,
      ]),
    );
    return state.copyWith(
      phase: SessionPhase.running,
      plan: updatedPlan,
      currentStepIndex: startIndex,
      remainingDuration: Duration(seconds: extraSteps.first.durationSeconds),
    );
  }

  /// Moves to the previous exercise (clamped at index 0) and resets its timer.
  SessionMachineState previous(SessionMachineState state) {
    if (state.phase == SessionPhase.completed ||
        state.phase == SessionPhase.cancelled ||
        state.plan.steps.isEmpty) {
      return state;
    }
    final prevIndex = (state.currentStepIndex - 1).clamp(
      0,
      state.plan.steps.length - 1,
    );
    return state.copyWith(
      phase: SessionPhase.running,
      currentStepIndex: prevIndex,
      remainingDuration: Duration(
        seconds: state.plan.steps[prevIndex].durationSeconds,
      ),
    );
  }

  /// Restarts the current step's timer.
  SessionMachineState restartStep(SessionMachineState state) {
    final step = state.currentStep;
    if (step == null) return state;
    return state.copyWith(
      phase: SessionPhase.running,
      remainingDuration: Duration(seconds: step.durationSeconds),
    );
  }

  /// Completes the session immediately.
  SessionMachineState finish(SessionMachineState state) {
    return state.copyWith(
      phase: SessionPhase.completed,
      remainingDuration: Duration.zero,
      painAfter: state.painAfter ?? state.painBefore,
    );
  }

  /// Cancels the session early, preserving [completedSteps].
  SessionMachineState cancel(SessionMachineState state) {
    return state.copyWith(
      phase: SessionPhase.cancelled,
      remainingDuration: Duration.zero,
    );
  }
}
