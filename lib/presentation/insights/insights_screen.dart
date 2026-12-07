import 'package:flutter/material.dart';

/// Placeholder screen for pain trends and session insights.
class InsightsScreen extends StatelessWidget {
  /// Creates an [InsightsScreen].
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: Semantics(
        label: 'Insights screen',
        child: const Center(
          child: Text('Insights — Coming Soon'),
        ),
      ),
    );
  }
}
