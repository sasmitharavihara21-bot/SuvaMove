import 'package:flutter/material.dart';

/// Placeholder screen listing guided mobility and pain-relief routines.
class RoutinesScreen extends StatelessWidget {
  /// Creates a [RoutinesScreen].
  const RoutinesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Routines')),
      body: Semantics(
        label: 'Routines screen',
        child: const Center(
          child: Text('Routines — Coming Soon'),
        ),
      ),
    );
  }
}
