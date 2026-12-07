import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/providers/auth_provider.dart';

/// Placeholder screen for the interactive body pain/stiffness map.
class BodyMapScreen extends ConsumerWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(authViewModelProvider).isLoading;

    return Scaffold(
      appBar: AppBar(title: const Text('Body Map')),
      body: Semantics(
        label: 'Body map screen',
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Body Map — Coming Soon'),
              const SizedBox(height: 16),
              // Temporary logout action to test the full auth + guard flow.
              OutlinedButton.icon(
                onPressed: isLoading
                    ? null
                    : () => ref.read(authViewModelProvider.notifier).logout(),
                icon: const Icon(Icons.logout),
                label: const Text('Log out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
