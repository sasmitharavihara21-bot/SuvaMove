import 'package:suvamove/core/errors/app_failure.dart';

/// Summary of a completed [SyncService.syncNow] cycle.
class SyncSummary {
  /// Creates a [SyncSummary].
  const SyncSummary({
    required this.pushed,
    required this.pulled,
    required this.conflictsResolved,
    required this.failed,
    required this.duration,
  });

  /// Number of local records successfully pushed to Firestore.
  final int pushed;

  /// Number of remote records pulled and applied locally.
  final int pulled;

  /// Number of conflicts resolved via last-write-wins.
  final int conflictsResolved;

  /// Number of records that exhausted retries and are marked `failed`.
  final int failed;

  /// Total elapsed duration of the sync cycle.
  final Duration duration;

  @override
  String toString() =>
      'SyncSummary(pushed: $pushed, pulled: $pulled, '
      'conflicts: $conflictsResolved, failed: $failed, '
      'durationMs: ${duration.inMilliseconds})';
}

/// High-level synchronization status exposed to the UI.
sealed class SyncStatus {
  /// Creates a [SyncStatus].
  const SyncStatus();

  /// All local changes are synced as of [lastSyncedAt].
  const factory SyncStatus.synced(DateTime? lastSyncedAt) = SyncStatusSynced;

  /// A sync cycle is currently running with [progressLabel].
  const factory SyncStatus.syncing(String progressLabel) = SyncStatusSyncing;

  /// Device is offline; local changes are queued safely in Drift.
  const factory SyncStatus.offline() = SyncStatusOffline;

  /// There are [count] local changes waiting to be pushed.
  const factory SyncStatus.pending(int count) = SyncStatusPending;

  /// The last sync cycle encountered a fatal [failure].
  const factory SyncStatus.error(AppFailure failure) = SyncStatusError;
}

/// Synced state carrying the latest sync timestamp.
final class SyncStatusSynced extends SyncStatus {
  /// Creates a [SyncStatusSynced].
  const SyncStatusSynced(this.lastSyncedAt);

  /// Timestamp of the last completed sync, if any.
  final DateTime? lastSyncedAt;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStatusSynced && other.lastSyncedAt == lastSyncedAt);

  @override
  int get hashCode => lastSyncedAt.hashCode;
}

/// Active syncing state carrying a short progress description.
final class SyncStatusSyncing extends SyncStatus {
  /// Creates a [SyncStatusSyncing].
  const SyncStatusSyncing(this.progressLabel);

  /// Human-readable description of the current sync phase.
  final String progressLabel;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStatusSyncing && other.progressLabel == progressLabel);

  @override
  int get hashCode => progressLabel.hashCode;
}

/// Offline state when no network connectivity is available.
final class SyncStatusOffline extends SyncStatus {
  /// Creates a [SyncStatusOffline].
  const SyncStatusOffline();
}

/// Pending state when local edits are queued for upload.
final class SyncStatusPending extends SyncStatus {
  /// Creates a [SyncStatusPending].
  const SyncStatusPending(this.count);

  /// Number of pending local records.
  final int count;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStatusPending && other.count == count);

  @override
  int get hashCode => count.hashCode;
}

/// Error state carrying the mapped [AppFailure].
final class SyncStatusError extends SyncStatus {
  /// Creates a [SyncStatusError].
  const SyncStatusError(this.failure);

  /// The typed failure that halted sync.
  final AppFailure failure;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncStatusError && other.failure == failure);

  @override
  int get hashCode => failure.hashCode;
}
