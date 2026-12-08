import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';

/// Placeholder screen for the interactive body pain/stiffness map.
class BodyMapScreen extends ConsumerWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(authViewModelProvider).isLoading;

    return Semantics(
      label: 'Body map screen',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Body Map — Coming Soon'),
              const SizedBox(height: 16),
              // TODO(prompt-9): Remove temporary test pain entry hook.
              OutlinedButton(
                onPressed: () async {
                  await ref.read(painCommandProvider.notifier).create(
                        bodyArea: 'neck',
                        side: 'both',
                        painLevel: 4,
                        painType: 'stiff',
                      );
                },
                child: const Text('Add test pain entry'),
              ),
              const SizedBox(height: 16),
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
