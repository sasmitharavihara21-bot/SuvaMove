import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/sync/sync_models.dart';

/// Navy status banner shown under the app bar when the device is offline.
class OfflineBanner extends StatelessWidget {
  /// Creates an [OfflineBanner].
  const OfflineBanner({
    required this.status,
    this.pendingCount = 0,
    super.key,
  });

  /// Current synchronization status.
  final SyncStatus status;

  /// Number of local changes waiting to sync when online.
  final int pendingCount;

  @override
  Widget build(BuildContext context) {
    if (status is! SyncStatusOffline) {
      return const SizedBox.shrink();
    }

    final noun = pendingCount == 1 ? 'change' : 'changes';
    final text = 'Offline · $pendingCount $noun will sync later';

    return Semantics(
      liveRegion: true,
      label: text,
      child: Container(
        width: double.infinity,
        color: SuvaTheme.navy,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.cloud_off, color: Colors.white, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
