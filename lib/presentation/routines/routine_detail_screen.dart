import 'package:flutter/material.dart';

/// Placeholder screen showing details for a specific routine.
class RoutineDetailScreen extends StatelessWidget {
  /// Creates a [RoutineDetailScreen] for the given [routineId].
  const RoutineDetailScreen({required this.routineId, super.key});

  /// Identifier of the selected routine.
  final String routineId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Routine Details')),
      body: Semantics(
        label: 'Routine detail screen for $routineId',
        child: Center(
          child: Text('Routine $routineId — Coming Soon'),
        ),
      ),
    );
  }
}
