import 'package:flutter/material.dart';

/// Placeholder screen for configuring movement break reminders.
class BreaksScreen extends StatelessWidget {
  /// Creates a [BreaksScreen].
  const BreaksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Breaks')),
      body: Semantics(
        label: 'Breaks screen',
        child: const Center(
          child: Text('Movement Breaks — Coming Soon'),
        ),
      ),
    );
  }
}
