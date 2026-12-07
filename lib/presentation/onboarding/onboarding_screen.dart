import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/providers/auth_provider.dart';

// TODO(onboarding): Replace this temporary disclaimer screen with the full
// 3-step onboarding flow in Prompt 15.
/// Temporary onboarding screen displaying the medical safety disclaimer.
class OnboardingScreen extends ConsumerWidget {
  /// Creates an [OnboardingScreen].
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final authState = ref.watch(authViewModelProvider);
    final isLoading = authState.isLoading;
    final failureMessage = authState.hasError
        ? (authState.error is AppFailure
            ? (authState.error! as AppFailure).message
            : 'Unable to save your preference. Please try again.')
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Before you begin')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Semantics(
                label: 'Onboarding medical disclaimer',
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.health_and_safety_outlined,
                          size: 48,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'General stiffness relief, not medical advice',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'SuvaMove offers gentle movement and posture routines that may help relieve everyday stiffness. It does not diagnose, treat, or cure any medical condition.\n\nStop immediately if you feel sharp pain, numbness, or dizziness, and consult a healthcare professional for severe or repeated high pain.',
                          style: theme.textTheme.bodyMedium,
                        ),
                        if (failureMessage != null) ...[
                          const SizedBox(height: 16),
                          Text(
                            failureMessage,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: isLoading
                              ? null
                              : () => ref
                                  .read(authViewModelProvider.notifier)
                                  .acceptDisclaimer(),
                          child: isLoading
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text('Accept and continue'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
