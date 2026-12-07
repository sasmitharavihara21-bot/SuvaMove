import 'package:flutter/material.dart';

/// Placeholder screen for creating or editing a custom mobility routine.
class RoutineBuilderScreen extends StatelessWidget {
  /// Creates a [RoutineBuilderScreen].
  const RoutineBuilderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Routine Builder')),
      body: Semantics(
        label: 'Routine builder screen',
        child: const Center(
          child: Text('Routine Builder — Coming Soon'),
        ),
      ),
    );
  }
}
