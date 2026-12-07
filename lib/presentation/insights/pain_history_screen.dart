import 'package:flutter/material.dart';

/// Placeholder screen for viewing logged pain history entries.
class PainHistoryScreen extends StatelessWidget {
  /// Creates a [PainHistoryScreen].
  const PainHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pain History')),
      body: Semantics(
        label: 'Pain history screen',
        child: const Center(
          child: Text('Pain History — Coming Soon'),
        ),
      ),
    );
  }
}
