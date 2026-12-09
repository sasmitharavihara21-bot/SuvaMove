import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/sync/sync_models.dart';

/// Progress phases reported while [LogoutPolicy] executes.
enum LogoutStep {
  /// Idle.
  idle,

  /// Pushing unsynced local changes before signing out.
  syncingPendingChanges,

  /// Cancelling scheduled local break notifications and stopping sync.
  cleaningUp,

  /// Signing out of Firebase Auth.
  signingOut,
}

/// Outcome of a [LogoutPolicy.execute] call.
sealed class LogoutOutcome {
  const LogoutOutcome();
}

/// Sign-out completed cleanly.
final class LogoutCompleted extends LogoutOutcome {
  /// Creates a [LogoutCompleted].
  const LogoutCompleted();
}

/// Device is offline while [pendingCount] local changes remain unsynced;
/// UI must warn the user and ask for explicit confirmation.
final class LogoutNeedsOfflineConfirmation extends LogoutOutcome {
  /// Creates a [LogoutNeedsOfflineConfirmation].
  const LogoutNeedsOfflineConfirmation({
    required this.pendingCount,
    required this.warningMessage,
  });

  /// Number of unsynced rows on this device.
  final int pendingCount;

  /// User-facing explanation message.
  final String warningMessage;
}

/// Logout failed with a typed [AppFailure] (for example final sync or sign-out).
final class LogoutFailed extends LogoutOutcome {
  /// Creates a [LogoutFailed].
  const LogoutFailed(this.failure);

  /// Failure surfaced to the UI.
  final AppFailure failure;
}

/// Coordinates safe offline-first sign-out sequencing:
/// - If `pendingCount > 0` and online, attempts one final sync first.
/// - If `pendingCount > 0` and offline (unless [confirmOfflinePending] is true),
///   returns [LogoutNeedsOfflineConfirmation] with a clear warning.
/// - Cancels scheduled break reminders, stops [SyncService], and signs out.
class LogoutPolicy {
  /// Creates a [LogoutPolicy].
  const LogoutPolicy({
    required this.isConnected,
    required this.getPendingCount,
    required this.syncNow,
    required this.cancelReminders,
    required this.stopSync,
    required this.signOut,
  });

  /// Checks current network connectivity.
  final Future<bool> Function() isConnected;

  /// Returns unsynced local change count for the current user.
  final Future<int> Function() getPendingCount;

  /// Runs one final sync cycle when online with pending changes.
  final Future<Result<SyncSummary>> Function() syncNow;

  /// Cancels all scheduled local break notifications.
  final Future<Result<void>> Function() cancelReminders;

  /// Stops background sync timers and listeners.
  final void Function() stopSync;

  /// Signs out from Firebase Auth.
  final Future<Result<void>> Function() signOut;

  /// Builds the exact offline-pending warning text.
  static String offlineWarningFor(int count) {
    final noun = count == 1 ? 'change' : 'changes';
    final verb = count == 1 ? 'is' : 'are';
    return 'You have $count $noun that $verb not synced yet. '
        'They will stay on this phone and sync when you log in again on this device.';
  }

  /// Executes the logout policy.
  ///
  /// Set [confirmOfflinePending] to `true` after the user explicitly confirms
  /// signing out while offline with unsynced changes.
  Future<LogoutOutcome> execute({
    bool confirmOfflinePending = false,
    void Function(LogoutStep step)? onProgress,
  }) async {
    final pending = await getPendingCount();
    if (pending > 0) {
      final online = await isConnected();
      if (!online) {
        if (!confirmOfflinePending) {
          return LogoutNeedsOfflineConfirmation(
            pendingCount: pending,
            warningMessage: offlineWarningFor(pending),
          );
        }
      } else {
        onProgress?.call(LogoutStep.syncingPendingChanges);
        final syncRes = await syncNow();
        if (syncRes.isFailure && !confirmOfflinePending) {
          final failure = syncRes.fold(
            onSuccess: (_) => const UnknownFailure(),
            onFailure: (f) => f,
          );
          return LogoutFailed(failure);
        }
      }
    }

    onProgress?.call(LogoutStep.cleaningUp);
    await cancelReminders();
    stopSync();

    onProgress?.call(LogoutStep.signingOut);
    final signOutRes = await signOut();
    return signOutRes.fold(
      onSuccess: (_) => const LogoutCompleted(),
      onFailure: LogoutFailed.new,
    );
  }
}
