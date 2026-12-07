import 'package:flutter/material.dart';

/// Placeholder screen for running a guided mobility session.
class SessionScreen extends StatelessWidget {
  /// Creates a [SessionScreen] for the given [sessionId].
  const SessionScreen({required this.sessionId, super.key});

  /// Identifier of the active routine or session.
  final String sessionId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Guided Session')),
      body: Semantics(
        label: 'Guided session screen for $sessionId',
        child: Center(
          child: Text('Session $sessionId — Coming Soon'),
        ),
      ),
    );
  }
}
