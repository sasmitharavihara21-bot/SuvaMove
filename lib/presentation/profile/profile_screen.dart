import 'package:flutter/material.dart';

/// Placeholder screen for user profile and preferences.
class ProfileScreen extends StatelessWidget {
  /// Creates a [ProfileScreen].
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Semantics(
        label: 'Profile screen',
        child: const Center(
          child: Text('Profile — Coming Soon'),
        ),
      ),
    );
  }
}
