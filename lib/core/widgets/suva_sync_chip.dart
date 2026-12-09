import 'package:flutter/material.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/sync/sync_models.dart';

/// Compact pill chip showing the current [SyncStatus] with icon and text.
class SuvaSyncChip extends StatelessWidget {
  /// Creates a [SuvaSyncChip].
  const SuvaSyncChip({
    required this.status,
    this.onTap,
    super.key,
  });

  /// Current synchronization status.
  final SyncStatus status;

  /// Optional tap handler (for manual sync or retry).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final painColors =
        theme.extension<PainScaleColors>() ?? PainScaleColors.light;

    final (Widget icon, String label, Color bg, Color fg) = switch (status) {
      SyncStatusSynced() => (
          Icon(Icons.cloud_done_outlined, size: 16, color: painColors.mild),
          'Synced',
          painColors.mild.withValues(alpha: 0.14),
          theme.colorScheme.onSurface,
        ),
      SyncStatusSyncing() => (
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: theme.colorScheme.primary,
            ),
          ),
          'Syncing',
          theme.colorScheme.primaryContainer,
          theme.colorScheme.onPrimaryContainer,
        ),
      SyncStatusOffline() => (
          Icon(Icons.cloud_off_outlined, size: 16, color: theme.colorScheme.onSurfaceVariant),
          'Offline',
          theme.colorScheme.surfaceContainerHighest,
          theme.colorScheme.onSurface,
        ),
      SyncStatusPending(:final count) => (
          Icon(Icons.cloud_upload_outlined, size: 16, color: theme.colorScheme.onSurface),
          'Pending $count',
          painColors.moderate.withValues(alpha: 0.25),
          theme.colorScheme.onSurface,
        ),
      SyncStatusError() => (
          Icon(Icons.error_outline, size: 16, color: theme.colorScheme.error),
          'Retry sync',
          theme.colorScheme.error.withValues(alpha: 0.14),
          theme.colorScheme.error,
        ),
    };

    return Semantics(
      button: onTap != null,
      liveRegion: true,
      label: 'Sync status: $label',
      child: Material(
        color: bg,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  icon,
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
