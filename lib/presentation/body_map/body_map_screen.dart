import 'package:flutter/material.dart';

/// Placeholder screen for the interactive body pain/stiffness map.
class BodyMapScreen extends StatelessWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Body Map')),
      body: Semantics(
        label: 'Body map screen',
        child: const Center(
          child: Text('Body Map — Coming Soon'),
        ),
      ),
    );
  }
}
