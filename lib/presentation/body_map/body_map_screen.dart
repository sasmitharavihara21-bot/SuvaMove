import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:uuid/uuid.dart';

/// Placeholder screen for the interactive body pain/stiffness map.
class BodyMapScreen extends ConsumerWidget {
  /// Creates a [BodyMapScreen].
  const BodyMapScreen({super.key});

  String _formatSyncStatus(SyncStatus? status) {
    return switch (status) {
      null => 'Initializing...',
      SyncStatusSynced(:final lastSyncedAt) =>
        lastSyncedAt == null ? 'Synced' : 'Synced (${lastSyncedAt.toLocal()})',
      SyncStatusSyncing(:final progressLabel) => progressLabel,
      SyncStatusOffline() => 'Offline',
      SyncStatusPending(:final count) => 'Pending ($count)',
      SyncStatusError(:final failure) => 'Error: ${failure.message}',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isLoading = ref.watch(authViewModelProvider).isLoading;
    final syncStatus = ref.watch(syncStatusProvider).asData?.value;
    final pendingCount = ref.watch(pendingCountProvider).asData?.value ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Body Map')),
      body: Semantics(
        label: 'Body map screen',
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Body Map — Coming Soon'),
                const SizedBox(height: 16),
                // TODO(prompt-8/9): Remove temporary sync debug hooks.
                Text(
                  'Sync: ${_formatSyncStatus(syncStatus)} | Pending: $pendingCount',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    OutlinedButton(
                      onPressed: () =>
                          ref.read(syncServiceProvider).syncNow(manual: true),
                      child: const Text('Sync now'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        final uid = ref.read(currentUserProvider)?.uid;
                        if (uid == null) return;
                        final now = DateTime.now().toUtc();
                        await ref.read(appDatabaseProvider).painDao.insertEntry(
                              PainEntriesCompanion.insert(
                                id: const Uuid().v4(),
                                userId: uid,
                                createdAt: now,
                                updatedAt: now,
                                bodyArea: 'neck',
                                side: 'both',
                                painLevel: 4,
                                painType: 'stiff',
                                loggedAt: now,
                              ),
                            );
                      },
                      child: const Text('Add test pain entry'),
                    ),
                  ],
                ),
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
      ),
    );
  }
}
