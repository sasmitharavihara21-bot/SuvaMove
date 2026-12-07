import 'package:flutter/material.dart';

/// Placeholder screen for initial user onboarding and safety guidance.
class OnboardingScreen extends StatelessWidget {
  /// Creates an [OnboardingScreen].
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Welcome to SuvaMove')),
      body: Semantics(
        label: 'Onboarding screen',
        child: const Center(
          child: Text('Onboarding — Coming Soon'),
        ),
      ),
    );
  }
}
