import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:suvamove/core/widgets/suva_components.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/providers/onboarding_providers.dart';

/// Full 3-step onboarding wizard (`/onboarding`) preserving state in
/// [onboardingProvider] across rebuilds and rotation.
class OnboardingScreen extends ConsumerStatefulWidget {
  /// Creates an [OnboardingScreen].
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  late final TextEditingController _nameController;

  static const List<(String, String)> _workTypes = [
    ('desk', 'Desk worker'),
    ('student', 'Student'),
    ('driver', 'Driver'),
    ('other', 'Other'),
  ];

  @override
  void initState() {
    super.initState();
    final initial = ref.read(onboardingProvider).displayName;
    _nameController = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final res = await ref.read(onboardingProvider.notifier).complete();
    if (!mounted) return;
    res.fold(
      onSuccess: (_) => context.go('/body'),
      onFailure: (_) {},
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final state = ref.watch(onboardingProvider);
    final notifier = ref.read(onboardingProvider.notifier);

    if (_nameController.text != state.displayName &&
        !FocusScope.of(context).hasFocus) {
      _nameController.text = state.displayName;
    }

    final stepNumber = state.step + 1;
    final progress = stepNumber / OnboardingState.totalSteps;

    return Scaffold(
      appBar: AppBar(
        leading: state.step > 0
            ? Semantics(
                label: 'Previous step',
                button: true,
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  tooltip: 'Back',
                  onPressed: state.isSaving ? null : notifier.previousStep,
                  icon: const Icon(Icons.arrow_back),
                ),
              )
            : null,
        title: Text('Step $stepNumber of ${OnboardingState.totalSteps}'),
        actions: [
          if (state.canSkip)
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
              ),
              onPressed: state.isSaving ? null : notifier.skipStep,
              child: const Text('Skip'),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Semantics(
              label:
                  'Onboarding progress, step $stepNumber of ${OnboardingState.totalSteps}',
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (state.saveFailure != null) ...[
                          SuvaCard(
                            color: theme.colorScheme.errorContainer,
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.error_outline,
                                  color: theme.colorScheme.onErrorContainer,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    state.saveFailure!.message,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color:
                                          theme.colorScheme.onErrorContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (state.step == 0)
                          _WelcomeStep(
                            controller: _nameController,
                            nameError: state.nameError,
                            enabled: !state.isSaving,
                            onNameChanged: notifier.setDisplayName,
                          )
                        else if (state.step == 1)
                          _AboutYourDayStep(
                            workTypes: _workTypes,
                            selectedWorkType: state.workType,
                            selectedAreas: state.painAreas,
                            onSelectWorkType: notifier.setWorkType,
                            onToggleArea: notifier.togglePainArea,
                          )
                        else
                          _BeforeYouStartStep(
                            disclaimerChecked: state.disclaimerChecked,
                            remindersEnabled: state.remindersEnabled,
                            isSaving: state.isSaving,
                            onDisclaimerChanged: notifier.setDisclaimerChecked,
                            onRemindersChanged: notifier.setRemindersEnabled,
                          ),
                        const SizedBox(height: 24),
                        if (state.step < 2)
                          PrimaryButton(
                            label: 'Next',
                            onPressed: state.isSaving
                                ? null
                                : () => notifier.nextStep(),
                          )
                        else
                          PrimaryButton(
                            label: 'Get started',
                            isLoading: state.isSaving,
                            onPressed: state.canFinish ? _finish : null,
                          ),
                        if (state.step > 0) ...[
                          const SizedBox(height: 10),
                          SecondaryButton(
                            label: 'Back',
                            onPressed:
                                state.isSaving ? null : notifier.previousStep,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeStep extends StatelessWidget {
  const _WelcomeStep({
    required this.controller,
    required this.nameError,
    required this.enabled,
    required this.onNameChanged,
  });

  final TextEditingController controller;
  final String? nameError;
  final bool enabled;
  final ValueChanged<String> onNameChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Welcome',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Short guided routines for the aches of a long day',
          style: theme.textTheme.titleMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        const _BenefitRow(
          icon: Icons.touch_app_outlined,
          text: 'Tap where it hurts',
        ),
        const SizedBox(height: 12),
        const _BenefitRow(
          icon: Icons.self_improvement_outlined,
          text: 'Follow a guided routine',
        ),
        const SizedBox(height: 12),
        const _BenefitRow(
          icon: Icons.notifications_none_rounded,
          text: 'Take regular breaks',
        ),
        const SizedBox(height: 24),
        SuvaTextField(
          label: 'Your name',
          controller: controller,
          hintText: 'Alex',
          errorText: nameError,
          enabled: enabled,
          textInputAction: TextInputAction.done,
          onChanged: onNameChanged,
        ),
      ],
    );
  }
}

class _BenefitRow extends StatelessWidget {
  const _BenefitRow({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SuvaCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutYourDayStep extends StatelessWidget {
  const _AboutYourDayStep({
    required this.workTypes,
    required this.selectedWorkType,
    required this.selectedAreas,
    required this.onSelectWorkType,
    required this.onToggleArea,
  });

  final List<(String, String)> workTypes;
  final String selectedWorkType;
  final Set<String> selectedAreas;
  final ValueChanged<String> onSelectWorkType;
  final ValueChanged<String> onToggleArea;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'About your day',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Optional — helps SuvaMove suggest relevant stretches.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'What best describes your day?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        SuvaChipGroup<String>(
          items: workTypes.map((e) => e.$1).toList(),
          selected: {selectedWorkType},
          labelBuilder: (key) =>
              workTypes.firstWhere((e) => e.$1 == key, orElse: () => (key, key)).$2,
          onToggle: onSelectWorkType,
        ),
        const SizedBox(height: 24),
        Text(
          'Where do you usually feel stiff?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        SuvaChipGroup<String>(
          items: BodyArea.values.map((e) => e.name).toList(),
          selected: selectedAreas,
          multiSelect: true,
          labelBuilder: (key) => BodyArea.fromString(key).label,
          onToggle: onToggleArea,
        ),
      ],
    );
  }
}

class _BeforeYouStartStep extends StatelessWidget {
  const _BeforeYouStartStep({
    required this.disclaimerChecked,
    required this.remindersEnabled,
    required this.isSaving,
    required this.onDisclaimerChanged,
    required this.onRemindersChanged,
  });

  final bool disclaimerChecked;
  final bool remindersEnabled;
  final bool isSaving;
  final ValueChanged<bool> onDisclaimerChanged;
  final ValueChanged<bool> onRemindersChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Before you start',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 16),
        SuvaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.health_and_safety_outlined,
                    color: theme.colorScheme.primary,
                    size: 26,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Safety & disclaimer',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'SuvaMove offers general stiffness relief, not medical advice. Stop if anything feels sharp, and see a doctor if pain is severe or keeps coming back.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: isSaving
                    ? null
                    : () => onDisclaimerChanged(!disclaimerChecked),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        height: 48,
                        child: Checkbox(
                          value: disclaimerChecked,
                          onChanged: isSaving
                              ? null
                              : (v) => onDisclaimerChanged(v ?? false),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'I understand',
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SuvaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Remind me to take movement breaks',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Semantics(
                    label: 'Remind me to take movement breaks',
                    toggled: remindersEnabled,
                    child: SizedBox(
                      height: 48,
                      child: Switch(
                        value: remindersEnabled,
                        onChanged: isSaving ? null : onRemindersChanged,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Notifications permission is requested later, only when you create your first break schedule.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
