import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';

/// Ordered stages of permanent account deletion.
enum AccountDeletionStep {
  /// Idle.
  idle('Preparing...'),

  /// Re-authenticating with the user's password after `requires-recent-login`.
  reauthenticating('Confirming your password...'),

  /// Cancelling local notifications and stopping background sync.
  cancellingNotifications('Cancelling reminders...'),

  /// Deleting all remote Firestore subcollections via REST `deleteAll`.
  deletingRemoteData('Deleting cloud data...'),

  /// Deleting all local Drift rows for this user.
  deletingLocalData('Removing data from this device...'),

  /// Deleting the Firebase Auth user account.
  deletingAuthAccount('Deleting account...'),

  /// Signing out to clear auth session state.
  signingOut('Finishing up...');

  const AccountDeletionStep(this.label);

  /// User-facing progress message.
  final String label;
}

/// Pure, testable service orchestrating permanent account and data deletion.
///
/// Sequencing:
/// 1. Optional password re-authentication (when retrying after `requires-recent-login`).
/// 2. Cancel all local break notifications and stop background sync.
/// 3. Delete all remote Firestore documents for every user collection.
/// 4. Delete all local Drift rows scoped to the user.
/// 5. Delete the Firebase Auth user record.
/// 6. Sign out.
///
/// Every step is idempotent on retry and surfaces typed [AppFailure] results
/// without throwing or silently ignoring half-deleted state.
class AccountDeletionService {
  /// Creates an [AccountDeletionService].
  const AccountDeletionService({
    required this.cancelNotifications,
    required this.stopSync,
    required this.remoteCollectionsForUid,
    required this.deleteLocalUserData,
    required this.deleteAuthAccount,
    required this.reauthenticate,
    required this.signOut,
  });

  /// Ordered list of Firestore user subcollections wiped during deletion.
  static const List<String> collectionOrder = [
    'routine_items',
    'routines',
    'pain_entries',
    'break_schedules',
    'session_logs',
    'favourites',
    'profile',
  ];

  /// Cancels all scheduled break notifications.
  final Future<Result<void>> Function() cancelNotifications;

  /// Stops active background sync timers/listeners.
  final void Function() stopSync;

  /// Returns a map of collection name -> `deleteAll()` callback for [uid].
  final Map<String, Future<Result<int>> Function()> Function(String uid)
      remoteCollectionsForUid;

  /// Permanently deletes all local Drift rows belonging to [uid].
  final Future<void> Function(String uid) deleteLocalUserData;

  /// Deletes the Firebase Auth user record.
  final Future<Result<void>> Function() deleteAuthAccount;

  /// Re-authenticates the signed-in user with their [password].
  final Future<Result<void>> Function(String password) reauthenticate;

  /// Signs out the current session.
  final Future<Result<void>> Function() signOut;

  /// Permanently deletes all cloud data, local data, and the auth user for [uid].
  Future<Result<void>> deleteAccount({
    required String uid,
    String? password,
    void Function(AccountDeletionStep step)? onProgress,
  }) async {
    if (password != null && password.isNotEmpty) {
      onProgress?.call(AccountDeletionStep.reauthenticating);
      final reauthRes = await reauthenticate(password);
      if (reauthRes.isFailure) return reauthRes;
    }

    onProgress?.call(AccountDeletionStep.cancellingNotifications);
    final cancelRes = await cancelNotifications();
    if (cancelRes.isFailure) return cancelRes;
    stopSync();

    onProgress?.call(AccountDeletionStep.deletingRemoteData);
    final collections = remoteCollectionsForUid(uid);
    for (final name in collectionOrder) {
      final deleter = collections[name];
      if (deleter == null) continue;
      final res = await deleter();
      if (res.isFailure) {
        return res.fold(
          onSuccess: (_) => const Success(null),
          onFailure: Failure.new,
        );
      }
    }

    onProgress?.call(AccountDeletionStep.deletingLocalData);
    try {
      await deleteLocalUserData(uid);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }

    onProgress?.call(AccountDeletionStep.deletingAuthAccount);
    final deleteUserRes = await deleteAuthAccount();
    if (deleteUserRes.isFailure) return deleteUserRes;

    onProgress?.call(AccountDeletionStep.signingOut);
    await signOut();
    return const Success(null);
  }
}
