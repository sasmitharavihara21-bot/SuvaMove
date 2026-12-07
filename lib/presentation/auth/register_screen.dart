import 'package:flutter/material.dart';

/// Placeholder screen for new account registration.
class RegisterScreen extends StatelessWidget {
  /// Creates a [RegisterScreen].
  const RegisterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Account')),
      body: Semantics(
        label: 'Register screen',
        child: const Center(
          child: Text('Create Account — Coming Soon'),
        ),
      ),
    );
  }
}
