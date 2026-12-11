import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/haptics.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/models/session_plan.dart';
import 'package:suvamove/domain/services/routine_discovery_service.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/domain/services/session_plan_builder.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Abstraction over periodic session ticks so tests run deterministically
/// without real timers.
abstract interface class SessionTicker {
  /// Starts emitting elapsed intervals to [onTick].
  void start(void Function(Duration elapsed) onTick);

  /// Stops ticking without disposing resources.
  void stop();

  /// Disposes the ticker permanently.
  void dispose();
}

/// Real [SessionTicker] using a 250 ms `Timer.periodic` backed by a monotonic
/// [Stopwatch] so timer drift does not accumulate.
class StopwatchSessionTicker implements SessionTicker {
  Timer? _timer;
  final Stopwatch _stopwatch = Stopwatch();
  Duration _lastElapsed = Duration.zero;

  @override
  void start(void Function(Duration elapsed) onTick) {
    stop();
    _stopwatch
      ..reset()
      ..start();
    _lastElapsed = Duration.zero;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final current = _stopwatch.elapsed;
      final delta = current - _lastElapsed;
      _lastElapsed = current;
      if (delta > Duration.zero) {
        onTick(delta);
      }
    });
  }

  @override
  void stop() {
    _timer?.cancel();
    _timer = null;
    _stopwatch.stop();
  }

  @override
  void dispose() => stop();
}

/// Abstraction over screen wakelock control.
abstract interface class WakelockService {
  /// Keeps the screen awake during an active session.
  Future<void> enable();

  /// Releases the screen wakelock.
  Future<void> disable();
}

/// Production [WakelockService] backed by `wakelock_plus`.
class WakelockPlusService implements WakelockService {
  /// Creates a [WakelockPlusService].
  const WakelockPlusService();

  @override
  Future<void> enable() => WakelockPlus.enable();

  @override
  Future<void> disable() => WakelockPlus.disable();
}

/// Abstraction over session haptic feedback.
abstract interface class HapticsService {
  /// Medium impact when advancing to the next exercise.
  Future<void> exerciseChanged();

  /// Heavy impact when completing a session.
  Future<void> sessionCompleted();
}

/// Production [HapticsService] backed by [AppHaptics] so the user's haptic
/// preference switch applies during guided sessions too.
class FlutterHapticsService implements HapticsService {
  /// Creates a [FlutterHapticsService].
  const FlutterHapticsService();

  @override
  Future<void> exerciseChanged() => AppHaptics.success();

  @override
  Future<void> sessionCompleted() => AppHaptics.heavy();
}

/// Factory provider creating [SessionTicker] instances.
final sessionTickerFactoryProvider = Provider<SessionTicker Function()>(
  (_) => StopwatchSessionTicker.new,
);

/// Provides [WakelockService].
final wakelockServiceProvider = Provider<WakelockService>(
  (_) => const WakelockPlusService(),
);

/// Provides [HapticsService].
final hapticsServiceProvider = Provider<HapticsService>(
  (_) => const FlutterHapticsService(),
);

/// UI state exposed by [SessionController].
class SessionUiState {
  /// Creates a [SessionUiState].
  const SessionUiState({
    required this.machine,
    this.sessionId,
    this.isSaving = false,
    this.isSaved = false,
    this.saveError,
    this.notFound = false,
    this.voiceUnavailableHint = false,
    this.isQuickReset = false,
  });

  /// Underlying pure [SessionMachineState].
  final SessionMachineState machine;

  /// Persisted `SessionLog.id`, if created.
  final String? sessionId;

  /// Whether a repository write is currently in progress.
  final bool isSaving;

  /// Whether the final completion/cancellation rating has been saved.
  final bool isSaved;

  /// Typed failure from the latest save attempt, if any.
  final AppFailure? saveError;

  /// `true` when the requested routine ID does not exist.
  final bool notFound;

  /// `true` when TTS failed or no engine was available on this device.
  final bool voiceUnavailableHint;

  /// `true` when this session is an auto/user-targeted Quick Reset.
  final bool isQuickReset;

  /// Returns a copy with updated fields.
  SessionUiState copyWith({
    SessionMachineState? machine,
    String? sessionId,
    bool? isSaving,
    bool? isSaved,
    AppFailure? saveError,
    bool clearSaveError = false,
    bool? notFound,
    bool? voiceUnavailableHint,
    bool? isQuickReset,
  }) {
    return SessionUiState(
      machine: machine ?? this.machine,
      sessionId: sessionId ?? this.sessionId,
      isSaving: isSaving ?? this.isSaving,
      isSaved: isSaved ?? this.isSaved,
      saveError: clearSaveError ? null : (saveError ?? this.saveError),
      notFound: notFound ?? this.notFound,
      voiceUnavailableHint: voiceUnavailableHint ?? this.voiceUnavailableHint,
      isQuickReset: isQuickReset ?? this.isQuickReset,
    );
  }
}

/// Auto-disposed controller managing a guided session for [planId] (a routine
/// ID or `'quick-reset'`).
class SessionController extends AsyncNotifier<SessionUiState> {
  /// Creates a [SessionController] for [planId].
  SessionController(this.planId);

  /// Routine ID or `'quick-reset'`.
  final String planId;

  static const SessionMachine _machine = SessionMachine();
  static const SessionPlanBuilder _planBuilder = SessionPlanBuilder();

  SessionTicker? _ticker;
  late WakelockService _wakelock;
  late HapticsService _haptics;
  late TtsService _tts;
  int? _lastSpokenCountdownSecond;
  List<SessionStep> _quickResetExercisePool = const [];
  bool _postSessionPainLogged = false;
  bool _disposed = false;

  @override
  Future<SessionUiState> build() async {
    _disposed = false;
    _postSessionPainLogged = false;
    _lastSpokenCountdownSecond = null;
    _wakelock = ref.read(wakelockServiceProvider);
    _haptics = ref.read(hapticsServiceProvider);
    _tts = ref.read(ttsServiceProvider);
    _ticker = ref.read(sessionTickerFactoryProvider)();

    ref.onDispose(() {
      _disposed = true;
      _ticker?.dispose();
      _wakelock.disable();
      _tts.stop();
    });

    final scaleIndex = planId.indexOf('?scale=');
    final effectivePlanId =
        scaleIndex >= 0 ? planId.substring(0, scaleIndex) : planId;
    final durationScale = scaleIndex >= 0
        ? (double.tryParse(planId.substring(scaleIndex + 7)) ?? 1.0)
        : 1.0;
    const discovery = RoutineDiscoveryService();

    final latestPainMap =
        ref.read(latestPainPerAreaProvider).asData?.value ?? const {};

    final isQuickReset = effectivePlanId == 'quick-reset';
    late final SessionPlan plan;
    if (isQuickReset) {
      final exercises =
          await ref.read(exerciseRepositoryProvider).watchAll().first;
      final steps = exercises
          .map(
            (e) => SessionStep(
              exerciseId: e.id,
              name: e.name,
              instructions: e.instructions,
              illustrationKey: e.illustrationKey,
              safetyNote: e.safetyNote,
              durationSeconds: e.durationSeconds,
              sidesMode: e.sidesMode,
            ),
          )
          .toList();
      _quickResetExercisePool = steps;

      final chosenArea = _chooseQuickResetArea(latestPainMap);
      plan = _planBuilder.quickReset(area: chosenArea, allExercises: steps);
    } else {
      final detail = await ref
          .read(routineRepositoryProvider)
          .watchById(effectivePlanId)
          .first;
      if (detail == null || detail.items.isEmpty) {
        return SessionUiState(
          machine: _machine.load(
            const SessionPlan(
              title: 'Routine not found',
              bodyArea: 'neck',
              routineId: null,
              steps: [],
            ),
          ),
          notFound: true,
        );
      }
      final steps = detail.items.map((itemWithEx) {
        final ex = itemWithEx.exercise;
        return SessionStep(
          exerciseId: itemWithEx.item.exerciseId,
          name: ex?.name ?? itemWithEx.item.exerciseId,
          instructions: ex?.instructions ?? '',
          illustrationKey: ex?.illustrationKey ?? itemWithEx.item.exerciseId,
          safetyNote: ex?.safetyNote ?? 'Stop if anything feels sharp.',
          durationSeconds: durationScale == 1.0
              ? itemWithEx.item.durationSeconds
              : discovery.scaleStepSeconds(
                  itemWithEx.item.durationSeconds,
                  durationScale,
                ),
          sidesMode: ex?.sidesMode ?? 'both',
        );
      }).toList();

      plan = _planBuilder.fromRoutine(
        routineId: detail.routine.id,
        title: detail.routine.name,
        bodyArea: detail.routine.targetArea,
        steps: steps,
      );
    }

    final defaultPain = latestPainMap[plan.bodyArea]?.painLevel ?? 5;
    return SessionUiState(
      machine: _machine.load(plan, defaultPain: defaultPain),
      isQuickReset: isQuickReset,
    );
  }

  /// Switches the target [BodyArea.name] of an active Quick Reset during
  /// [SessionPhase.preCheck].
  void selectQuickResetArea(String area) {
    final current = state.asData?.value;
    if (current == null ||
        !current.isQuickReset ||
        current.machine.phase != SessionPhase.preCheck ||
        _quickResetExercisePool.isEmpty) {
      return;
    }
    final latestPainMap =
        ref.read(latestPainPerAreaProvider).asData?.value ?? const {};
    final plan = _planBuilder.quickReset(
      area: area,
      allExercises: _quickResetExercisePool,
    );
    final defaultPain = latestPainMap[area]?.painLevel ?? current.machine.painBefore;
    state = AsyncData(
      current.copyWith(
        machine: _machine.load(plan, defaultPain: defaultPain),
      ),
    );
  }

  String _chooseQuickResetArea(Map<String, dynamic> latestPainMap) {
    final now = ref.read(clockProvider)();
    final recentRecords = <PainRecord>[];
    for (final entry in latestPainMap.values) {
      recentRecords.add(
        PainRecord(
          id: entry.id as String,
          bodyArea: entry.bodyArea as String,
          painLevel: entry.painLevel as int,
          loggedAt: entry.loggedAt as DateTime,
        ),
      );
    }

    final cutoff = now.toUtc().subtract(const Duration(hours: 48));
    final within48h = recentRecords
        .where((r) => !r.loggedAt.toUtc().isBefore(cutoff))
        .toList()
      ..sort((a, b) => b.painLevel.compareTo(a.painLevel));

    if (within48h.isNotEmpty) {
      return within48h.first.bodyArea;
    }

    final profile = ref.read(profileProvider).asData?.value;
    if (profile != null) {
      try {
        final decoded = jsonDecode(profile.painAreasJson);
        if (decoded is List && decoded.isNotEmpty) {
          return decoded.first.toString();
        }
      } catch (_) {
        // Ignore malformed JSON and fall back to neck.
      }
    }
    return 'neck';
  }

  /// Updates the pre-check painBefore rating.
  void setPainBefore(int value) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        machine: current.machine.copyWith(painBefore: value.clamp(0, 10)),
      ),
    );
  }

  /// Updates the post-session painAfter rating.
  void setPainAfter(int value) {
    final current = state.asData?.value;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        machine: current.machine.copyWith(painAfter: value.clamp(0, 10)),
      ),
    );
  }

  Future<void> _speakIfEnabled(String text) async {
    if (_disposed) return;
    if (!ref.read(voiceGuidanceEnabledProvider)) return;
    final ok = await _tts.speak(text);
    if (!ok && !_disposed) {
      final current = state.asData?.value;
      if (current != null && !current.voiceUnavailableHint) {
        state = AsyncData(current.copyWith(voiceUnavailableHint: true));
      }
    }
  }

  void _speakStepStart(SessionStep step) {
    final first = step.firstInstruction;
    final phrase = first.isEmpty ? step.name : '${step.name}. $first';
    _speakIfEnabled(phrase);
  }

  /// Begins the guided session, enables wakelock, starts ticker, and creates
  /// the initial [SessionLog].
  Future<void> begin(int painBefore) async {
    final current = state.asData?.value;
    if (current == null || current.notFound) return;

    _lastSpokenCountdownSecond = null;
    final nextMachine = _machine.begin(current.machine, painBefore);
    state = AsyncData(
      current.copyWith(machine: nextMachine, clearSaveError: true),
    );

    await _wakelock.enable();
    _ticker?.start(_onTick);
    if (nextMachine.currentStep != null &&
        nextMachine.phase == SessionPhase.running) {
      _speakStepStart(nextMachine.currentStep!);
    }

    if (current.sessionId == null) {
      final res = await ref.read(sessionRepositoryProvider).startSession(
            routineId: nextMachine.plan.routineId,
            bodyArea: nextMachine.plan.bodyArea,
            painBefore: nextMachine.painBefore,
            exercisesTotal: nextMachine.plan.steps.length,
          );
      if (_disposed) return;
      final latest = state.asData?.value;
      if (latest == null) return;
      res.fold(
        onSuccess: (log) {
          state = AsyncData(latest.copyWith(sessionId: log.id));
        },
        onFailure: (failure) {
          state = AsyncData(latest.copyWith(saveError: failure));
        },
      );
    }
  }

  void _onTick(Duration elapsed) {
    if (_disposed) return;
    final current = state.asData?.value;
    if (current == null) return;

    final prev = current.machine;
    final next = _machine.tick(prev, elapsed);
    if (identical(prev, next)) return;

    state = AsyncData(current.copyWith(machine: next));

    if (next.currentStepIndex != prev.currentStepIndex &&
        next.phase == SessionPhase.running) {
      _lastSpokenCountdownSecond = null;
      _haptics.exerciseChanged();
      final step = next.currentStep;
      if (step != null) {
        final isSideSwitch = step.sideLabel == 'Right side' &&
            prev.currentStep?.exerciseId == step.exerciseId;
        if (isSideSwitch) {
          _speakIfEnabled('Switch sides');
        } else {
          _speakStepStart(step);
        }
      }
    }

    if (next.phase == SessionPhase.resting &&
        prev.phase != SessionPhase.resting) {
      _lastSpokenCountdownSecond = null;
      final upcoming = next.nextStep;
      _speakIfEnabled(
        upcoming == null ? 'Rest' : 'Rest. Next: ${upcoming.name}',
      );
    }

    if (next.phase == SessionPhase.running) {
      final secs = next.remainingSeconds;
      if (secs >= 1 &&
          secs <= 3 &&
          secs != _lastSpokenCountdownSecond &&
          ref.read(voiceCountdownEnabledProvider)) {
        _lastSpokenCountdownSecond = secs;
        const words = {3: 'Three', 2: 'Two', 1: 'One'};
        _speakIfEnabled(words[secs]!);
      }
    }

    if (next.phase == SessionPhase.completed &&
        prev.phase != SessionPhase.completed) {
      _ticker?.stop();
      _wakelock.disable();
      _haptics.sessionCompleted();
      _speakIfEnabled('Well done');
    }
  }

  /// Pauses the active session.
  void pause() {
    final current = state.asData?.value;
    if (current == null) return;
    _ticker?.stop();
    _tts.stop();
    state = AsyncData(
      current.copyWith(machine: _machine.pause(current.machine)),
    );
  }

  /// Resumes a paused session.
  void resume() {
    final current = state.asData?.value;
    if (current == null) return;
    final next = _machine.resume(current.machine);
    state = AsyncData(current.copyWith(machine: next));
    if (next.phase == SessionPhase.running) {
      _ticker?.start(_onTick);
    }
  }

  /// Automatically pauses when the app is backgrounded while running or resting.
  void onAppBackgrounded() {
    final current = state.asData?.value;
    if (current == null) return;
    if (current.machine.phase == SessionPhase.running ||
        current.machine.phase == SessionPhase.resting) {
      pause();
    }
  }

  /// Skips to the next exercise or completes if on the final step.
  void skipNext() {
    final current = state.asData?.value;
    if (current == null) return;
    _tts.stop();
    _lastSpokenCountdownSecond = null;
    final next = _machine.skipNext(current.machine);
    state = AsyncData(current.copyWith(machine: next));
    if (next.phase == SessionPhase.completed) {
      _ticker?.stop();
      _wakelock.disable();
      _haptics.sessionCompleted();
      _speakIfEnabled('Well done');
    } else {
      _haptics.exerciseChanged();
    }
  }

  /// Skips the current step due to pain/discomfort, recording its exercise ID.
  void skipPainful() {
    final current = state.asData?.value;
    if (current == null) return;
    _tts.stop();
    _lastSpokenCountdownSecond = null;
    final next = _machine.skipPainful(current.machine);
    state = AsyncData(current.copyWith(machine: next));
    if (next.phase == SessionPhase.completed) {
      _ticker?.stop();
      _wakelock.disable();
      _haptics.sessionCompleted();
      _speakIfEnabled('Well done');
    } else {
      _haptics.exerciseChanged();
    }
  }

  /// Extends the completed session by 1 minute using the current plan's steps
  /// without creating a new `SessionLog`.
  Future<void> addOneMinute() async {
    final current = state.asData?.value;
    if (current == null || current.machine.phase != SessionPhase.completed) {
      return;
    }
    final extra = _planBuilder.buildOneMinuteExtension(current.machine.plan);
    if (extra.isEmpty) return;

    _lastSpokenCountdownSecond = null;
    final nextMachine = _machine.extendByOneMinute(current.machine, extra);
    state = AsyncData(
      current.copyWith(
        machine: nextMachine,
        isSaved: false,
        clearSaveError: true,
      ),
    );
    await _wakelock.enable();
    _ticker?.start(_onTick);
    _speakStepStart(extra.first);

    final logId = current.sessionId;
    if (logId != null) {
      await ref.read(sessionRepositoryProvider).extendSession(
            sessionId: logId,
            exercisesTotal: nextMachine.plan.steps.length,
          );
    }
  }

  /// Moves to the previous exercise.
  void previous() {
    final current = state.asData?.value;
    if (current == null) return;
    _tts.stop();
    _lastSpokenCountdownSecond = null;
    final next = _machine.previous(current.machine);
    state = AsyncData(current.copyWith(machine: next));
  }

  /// Ends the session early and transitions to the cancelled rating step.
  Future<void> requestEndEarly() async {
    final current = state.asData?.value;
    if (current == null) return;
    _ticker?.stop();
    _tts.stop();
    await _wakelock.disable();
    if (_disposed) return;
    state = AsyncData(
      current.copyWith(
        machine: _machine.cancel(current.machine),
        clearSaveError: true,
      ),
    );
  }

  /// Persists the final or partial session log via [SessionRepository].
  Future<Result<void>> submitRating({
    int? painAfter,
    bool skipped = false,
  }) async {
    final current = state.asData?.value;
    if (current == null) {
      return const Failure(UnknownFailure(message: 'No active session.'));
    }
    if (current.isSaving || current.isSaved) {
      return const Success(null);
    }

    _ticker?.stop();
    await _wakelock.disable();
    if (_disposed) return const Success(null);

    final effectivePainAfter =
        painAfter ?? current.machine.painAfter ?? current.machine.painBefore;
    state = AsyncData(
      current.copyWith(
        isSaving: true,
        clearSaveError: true,
        machine: current.machine.copyWith(painAfter: effectivePainAfter),
      ),
    );

    final repo = ref.read(sessionRepositoryProvider);
    var sessionId = current.sessionId;
    if (sessionId == null) {
      final startRes = await repo.startSession(
        routineId: current.machine.plan.routineId,
        bodyArea: current.machine.plan.bodyArea,
        painBefore: current.machine.painBefore,
        exercisesTotal: current.machine.plan.steps.length,
      );
      if (startRes is Failure) {
        final failure = (startRes as Failure).failure;
        if (!_disposed) {
          state = AsyncData(
            state.asData!.value.copyWith(isSaving: false, saveError: failure),
          );
        }
        return Failure(failure);
      }
      sessionId = startRes.getOrNull()!.id;
    }

    final isCompleted =
        current.machine.phase == SessionPhase.completed && !skipped;
    final res = isCompleted
        ? await repo.completeSession(
            sessionId: sessionId,
            painAfter: effectivePainAfter,
            exercisesCompleted: current.machine.completedSteps,
            exercisesTotal: current.machine.plan.steps.length,
            skippedExerciseIds: current.machine.skippedExerciseIds,
          )
        : await repo.cancelSession(
            sessionId: sessionId,
            exercisesCompleted: current.machine.completedSteps,
          );

    if (_disposed) return const Success(null);
    return res.fold(
      onSuccess: (_) async {
        if (isCompleted && !_postSessionPainLogged) {
          _postSessionPainLogged = true;
          final latestPainMap =
              ref.read(latestPainPerAreaProvider).asData?.value ?? const {};
          final prevEntry = latestPainMap[current.machine.plan.bodyArea];
          await ref.read(painRepositoryProvider).create(
                bodyArea: current.machine.plan.bodyArea,
                side: prevEntry?.side ?? 'both',
                painLevel: effectivePainAfter,
                painType: prevEntry?.painType ?? 'stiff',
                note: 'After ${current.machine.plan.title}',
              );
          if (_disposed) return const Success(null);
        }
        state = AsyncData(
          state.asData!.value.copyWith(
            sessionId: sessionId,
            isSaving: false,
            isSaved: true,
            clearSaveError: true,
          ),
        );
        return const Success(null);
      },
      onFailure: (failure) {
        state = AsyncData(
          state.asData!.value.copyWith(
            sessionId: sessionId,
            isSaving: false,
            saveError: failure,
          ),
        );
        return Failure(failure);
      },
    );
  }
}

/// Auto-disposed family provider for [SessionController].
final sessionControllerProvider = AsyncNotifierProvider.autoDispose
    .family<SessionController, SessionUiState, String>(
  SessionController.new,
);
