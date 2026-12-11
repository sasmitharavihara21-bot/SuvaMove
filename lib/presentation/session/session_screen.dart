import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/core/widgets/suva_pain_slider.dart';
import 'package:suvamove/core/widgets/suva_step_card.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

/// Full-screen, dark-navy guided mobility session player.
class SessionScreen extends ConsumerStatefulWidget {
  /// Creates a [SessionScreen] for [sessionId] (routine ID or `'quick-reset'`).
  const SessionScreen({
    required this.sessionId,
    this.durationScale = 1.0,
    super.key,
  });

  /// Routine ID or `'quick-reset'`.
  final String sessionId;

  /// Ephemeral duration multiplier for this session only (e.g. `0.75` or `1.0`).
  final double durationScale;

  @override
  ConsumerState<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends ConsumerState<SessionScreen>
    with WidgetsBindingObserver {
  String get _providerKey => widget.durationScale == 1.0
      ? widget.sessionId
      : '${widget.sessionId}?scale=${widget.durationScale}';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      ref
          .read(sessionControllerProvider(_providerKey).notifier)
          .onAppBackgrounded();
    }
  }

  Future<void> _confirmEndSession() async {
    final controller =
        ref.read(sessionControllerProvider(_providerKey).notifier);
    final shouldEnd = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('End session?'),
        content: const Text(
          'Your completed exercises will still be saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep going'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('End session'),
          ),
        ],
      ),
    );
    if (shouldEnd == true && mounted) {
      await controller.requestEndEarly();
    }
  }

  void _navigateBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/body');
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionAsync = ref.watch(sessionControllerProvider(_providerKey));
    final darkTheme = SuvaTheme.dark().copyWith(
      scaffoldBackgroundColor: SuvaTheme.navy,
    );

    return Theme(
      data: darkTheme,
      child: sessionAsync.when(
        loading: () => const Scaffold(
          backgroundColor: SuvaTheme.navy,
          body: SafeArea(
            child: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
        ),
        error: (error, stackTrace) {
          AppLogger.error('Unable to load session ($_providerKey)', error, stackTrace);
          return Scaffold(
            backgroundColor: SuvaTheme.navy,
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.error_outline,
                        color: Colors.white,
                        size: 48,
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Unable to load session',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'Retry',
                        onPressed: () => ref.invalidate(
                          sessionControllerProvider(_providerKey),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SecondaryButton(
                        label: 'Go back',
                        onPressed: _navigateBack,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
        data: (uiState) {
          if (uiState.notFound) {
            return Scaffold(
              backgroundColor: SuvaTheme.navy,
              appBar: AppBar(
                backgroundColor: SuvaTheme.navy,
                foregroundColor: Colors.white,
              ),
              body: EmptyState(
                icon: Icons.search_off,
                title: 'Routine not found',
                message: 'This routine could not be loaded.',
                actionLabel: 'Back',
                onAction: _navigateBack,
              ),
            );
          }

          final phase = uiState.machine.phase;
          final isActive = phase == SessionPhase.running ||
              phase == SessionPhase.resting ||
              phase == SessionPhase.paused;

          return PopScope(
            canPop: !isActive,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && isActive) {
                _confirmEndSession();
              }
            },
            child: Scaffold(
              backgroundColor: SuvaTheme.navy,
              body: SafeArea(
                child: switch (phase) {
                  SessionPhase.idle ||
                  SessionPhase.preCheck =>
                    _PreCheckView(
                      sessionId: _providerKey,
                      uiState: uiState,
                      onCancel: _navigateBack,
                    ),
                  SessionPhase.running ||
                  SessionPhase.resting ||
                  SessionPhase.paused =>
                    _ActiveSessionView(
                      sessionId: _providerKey,
                      uiState: uiState,
                      onClosePressed: _confirmEndSession,
                    ),
                  SessionPhase.completed ||
                  SessionPhase.cancelled =>
                    _CompletionView(
                      sessionId: _providerKey,
                      uiState: uiState,
                      onDoneHome: () => context.go('/body'),
                    ),
                },
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PreCheckView extends ConsumerWidget {
  const _PreCheckView({
    required this.sessionId,
    required this.uiState,
    required this.onCancel,
  });

  final String sessionId;
  final SessionUiState uiState;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final plan = uiState.machine.plan;
    final painBefore = uiState.machine.painBefore;
    final voiceEnabled = ref.watch(voiceGuidanceEnabledProvider);
    final durationText = ref
        .read(routineDurationCalculatorProvider)
        .formatDuration(plan.totalDurationSeconds);
    final controller =
        ref.read(sessionControllerProvider(sessionId).notifier);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: 'Close session',
              button: true,
              child: IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                color: Colors.white,
                onPressed: onCancel,
                icon: const Icon(Icons.close),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            plan.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${plan.steps.length} exercises · $durationText',
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
          ),
          if (uiState.isQuickReset) ...[
            const SizedBox(height: 16),
            Text(
              'Focus area',
              style: theme.textTheme.labelLarge?.copyWith(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final area in BodyArea.values) ...[
                    ChoiceChip(
                      label: Text(area.label),
                      selected: plan.bodyArea == area.name,
                      onSelected: (_) =>
                          controller.selectQuickResetArea(area.name),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'How strong is the pain now?',
            style: theme.textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          SuvaPainSlider(
            value: painBefore,
            onChanged: controller.setPainBefore,
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Voice guidance',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              'Spoken cues for steps, sides, and rest',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
            value: voiceEnabled,
            onChanged: (v) =>
                ref.read(voiceGuidanceEnabledProvider.notifier).setEnabled(v),
          ),
          const SizedBox(height: 20),
          if (painBefore >= 8) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.amberAccent),
              ),
              child: const Text(
                'Your pain is high today. Go gently, skip anything that hurts, and consider seeing a doctor if it persists.',
                style: TextStyle(color: Colors.white),
              ),
            ),
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Continue gently',
              onPressed: () => controller.begin(painBefore),
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Not now',
              onPressed: onCancel,
            ),
          ] else
            PrimaryButton(
              label: 'Begin',
              icon: Icons.play_arrow_rounded,
              onPressed: () => controller.begin(painBefore),
            ),
          const SizedBox(height: 16),
          Text(
            'Stop if anything feels sharp.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActiveSessionView extends ConsumerWidget {
  const _ActiveSessionView({
    required this.sessionId,
    required this.uiState,
    required this.onClosePressed,
  });

  final String sessionId;
  final SessionUiState uiState;
  final VoidCallback onClosePressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final machine = uiState.machine;
    final plan = machine.plan;
    final controller =
        ref.read(sessionControllerProvider(sessionId).notifier);
    final currentStep = machine.currentStep;
    final nextStep = machine.nextStep;
    final isPaused = machine.phase == SessionPhase.paused;
    final isResting = machine.phase == SessionPhase.resting;
    final remaining = machine.remainingSeconds;

    final liveAnnouncement = isResting
        ? 'Get ready for ${nextStep?.name ?? 'next exercise'} in $remaining'
        : remaining <= 3 && remaining > 0
            ? '$remaining'
            : '${currentStep?.name ?? ''}, Exercise ${machine.currentStepIndex + 1} of ${plan.steps.length}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Semantics(
                label: 'Close session',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  color: Colors.white,
                  onPressed: onClosePressed,
                  icon: const Icon(Icons.close),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      plan.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Exercise ${machine.currentStepIndex + 1} of ${plan.steps.length}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 48),
            ],
          ),
          Semantics(
            liveRegion: true,
            label: liveAnnouncement,
            child: const SizedBox.shrink(),
          ),
          const SizedBox(height: 12),
          if (isPaused) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.pause_circle_outline, color: Colors.white),
                  const SizedBox(width: 8),
                  Text(
                    'Paused',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (uiState.voiceUnavailableHint) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Voice guidance is unavailable on this device.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.white70,
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (isResting)
            Card(
              color: Colors.white.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Text(
                      'Get ready',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      nextStep?.name ?? '',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '$remaining',
                      style: theme.textTheme.displayMedium?.copyWith(
                        color: SuvaTheme.coral,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (currentStep != null) ...[
            if (currentStep.sideLabel != null) ...[
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: SuvaTheme.coral.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: SuvaTheme.coral),
                  ),
                  child: Text(
                    currentStep.sideLabel!,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            SuvaStepCard(
              exerciseName: currentStep.name,
              instructions: currentStep.instructions,
              illustrationKey: currentStep.illustrationKey,
              remainingSeconds: remaining,
              totalSeconds: currentStep.durationSeconds,
              stepIndex: machine.currentStepIndex,
              stepCount: plan.steps.length,
              darkVariant: true,
            ),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              Semantics(
                label: 'Previous exercise',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  color: Colors.white,
                  onPressed: machine.currentStepIndex > 0
                      ? controller.previous
                      : null,
                  icon: const Icon(Icons.skip_previous_rounded, size: 32),
                ),
              ),
              Semantics(
                label: isPaused ? 'Resume' : 'Pause',
                button: true,
                child: SizedBox(
                  width: 88,
                  height: 88,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SuvaTheme.coral,
                      foregroundColor: Colors.white,
                      shape: const CircleBorder(),
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: isPaused ? controller.resume : controller.pause,
                    child: Icon(
                      isPaused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                      size: 40,
                    ),
                  ),
                ),
              ),
              Semantics(
                label: 'Skip exercise',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  color: Colors.white,
                  onPressed: controller.skipNext,
                  icon: const Icon(Icons.skip_next_rounded, size: 32),
                ),
              ),
            ],
          ),
          if (isPaused) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                PrimaryButton(
                  label: 'Resume',
                  onPressed: controller.resume,
                ),
                SecondaryButton(
                  label: 'End session',
                  onPressed: onClosePressed,
                ),
              ],
            ),
          ],
          if (nextStep != null && !isResting) ...[
            const SizedBox(height: 16),
            Text(
              'Next: ${nextStep.name} · ${nextStep.durationSeconds} s',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
          if (!isResting && !isPaused) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: Colors.white70,
                ),
                onPressed: controller.skipPainful,
                icon: const Icon(Icons.healing_outlined, size: 18),
                label: const Text('Too painful? Skip'),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Stop if anything feels sharp.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: Colors.white70,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _CompletionView extends ConsumerWidget {
  const _CompletionView({
    required this.sessionId,
    required this.uiState,
    required this.onDoneHome,
  });

  final String sessionId;
  final SessionUiState uiState;
  final VoidCallback onDoneHome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final machine = uiState.machine;
    final isCancelled = machine.phase == SessionPhase.cancelled;
    final controller =
        ref.read(sessionControllerProvider(sessionId).notifier);
    final painAfter = machine.painAfter ?? machine.painBefore;
    final durationText = ref
        .read(routineDurationCalculatorProvider)
        .formatDuration(machine.elapsedTotal.inSeconds);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(
            isCancelled ? Icons.check_circle_outline : Icons.celebration_outlined,
            color: Colors.white,
            size: 56,
          ),
          const SizedBox(height: 12),
          Text(
            isCancelled ? 'Session ended early' : 'Nice work',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${machine.completedSteps} of ${machine.plan.steps.length} exercises · $durationText',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white70),
          ),
          if (machine.skippedExerciseIds.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '${machine.skippedExerciseIds.length} '
              '${machine.skippedExerciseIds.length == 1 ? 'exercise' : 'exercises'} '
              'skipped for comfort',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
            ),
          ],
          const SizedBox(height: 24),
          if (!uiState.isSaved) ...[
            Text(
              'How does it feel now?',
              style: theme.textTheme.titleMedium?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            SuvaPainSlider(
              value: painAfter,
              enabled: !uiState.isSaving,
              onChanged: controller.setPainAfter,
            ),
            if (uiState.saveError != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.error.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: theme.colorScheme.error),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      uiState.saveError!.message,
                      style: const TextStyle(color: Colors.white),
                    ),
                    const SizedBox(height: 8),
                    SecondaryButton(
                      label: 'Retry',
                      onPressed: () =>
                          controller.submitRating(painAfter: painAfter),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            PrimaryButton(
              label: 'Done',
              isLoading: uiState.isSaving,
              onPressed: () => controller.submitRating(painAfter: painAfter),
            ),
            if (!isCancelled && machine.plan.steps.isNotEmpty) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Add 1 minute',
                onPressed: uiState.isSaving ? null : controller.addOneMinute,
              ),
            ],
            if (isCancelled) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: uiState.isSaving
                    ? null
                    : () => controller.submitRating(skipped: true),
                child: const Text(
                  'Skip',
                  style: TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ] else ...[
            Card(
              color: Colors.white.withValues(alpha: 0.1),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    Text(
                      'Pain ${machine.painBefore} → $painAfter',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _resultMessage(machine.painBefore, painAfter),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            if (!isCancelled && machine.plan.steps.isNotEmpty) ...[
              SecondaryButton(
                label: 'Add 1 minute',
                onPressed: controller.addOneMinute,
              ),
              const SizedBox(height: 10),
            ],
            PrimaryButton(
              label: 'Back to Body',
              onPressed: onDoneHome,
            ),
          ],
        ],
      ),
    );
  }

  String _resultMessage(int before, int after) {
    if (after >= before + 2) {
      return 'Discomfort increased after moving. Please rest, avoid straining the area, and consider seeing a doctor if it continues.';
    }
    if (after < before) {
      return 'Gentle movement may have helped ease your stiffness.';
    }
    return 'Session saved to your activity log.';
  }
}
