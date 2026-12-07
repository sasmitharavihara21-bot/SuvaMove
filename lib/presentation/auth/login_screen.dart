import 'package:flutter/material.dart';

/// Placeholder screen for user sign-in.
class LoginScreen extends StatelessWidget {
  /// Creates a [LoginScreen].
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign In')),
      body: Semantics(
        label: 'Login screen',
        child: const Center(
          child: Text('Sign In — Coming Soon'),
        ),
      ),
    );
  }
}
