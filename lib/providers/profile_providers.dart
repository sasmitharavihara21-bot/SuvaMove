import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/app_version_info.dart';
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/services/account_deletion_service.dart';
import 'package:suvamove/data/services/logout_policy.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/onboarding_providers.dart';
import 'package:suvamove/providers/remote_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/theme_provider.dart';

/// Provides static [AppVersionInfo] metadata.
final appVersionInfoProvider = Provider<AppVersionInfo>(
  (_) => const AppVersionInfo(),
);

/// Field-level profile editor notifier (`About you` section).
class ProfileEditNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Validates and saves [displayName] (`2–50` chars).
  Future<Result<void>> updateDisplayName(String displayName) =>
      _run(() => ref.read(profileRepositoryProvider).updateDisplayName(displayName));

  /// Saves [workType].
  Future<Result<void>> updateWorkType(String workType) =>
      _run(() => ref.read(profileRepositoryProvider).updateWorkType(workType));

  /// Toggles [area] in [currentAreas] and saves immediately.
  Future<Result<void>> togglePainArea(
    List<String> currentAreas,
    String area,
  ) {
    final next = Set<String>.from(currentAreas);
    if (!next.remove(area)) {
      next.add(area);
    }
    final sorted = next.toList()..sort();
    return _run(
      () => ref.read(profileRepositoryProvider).updatePainAreas(sorted),
    );
  }

  Future<Result<T>> _run<T>(Future<Result<T>> Function() action) async {
    state = const AsyncLoading();
    final res = await action();
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [ProfileEditNotifier].
final profileEditProvider = AsyncNotifierProvider<ProfileEditNotifier, void>(
  ProfileEditNotifier.new,
);

/// Settings notifier managing theme mode, break reminders, and manual sync.
class SettingsNotifier extends AsyncNotifier<void> {
  @override
  FutureOr<void> build() {}

  /// Updates theme mode immediately (`shared_preferences` + app state) and
  /// saves to the user's profile when signed in.
  Future<Result<void>> setThemeModePref(String pref) async {
    await ref.read(themeModeProvider.notifier).setThemeModePref(pref);
    if (ref.read(currentUserProvider) == null) {
      return const Success(null);
    }
    final res =
        await ref.read(profileRepositoryProvider).updateDarkModePref(pref);
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }

  /// Updates `profile.remindersEnabled` and reschedules or cancels all local
  /// break notifications immediately.
  Future<Result<void>> setRemindersEnabled(bool enabled) async {
    state = const AsyncLoading();
    final res = await ref
        .read(profileRepositoryProvider)
        .updateRemindersEnabled(enabled);
    if (res.isFailure) {
      res.fold(
        onSuccess: (_) {},
        onFailure: (f) => state = AsyncError(f, StackTrace.current),
      );
      return res;
    }

    final reminderService = ref.read(breakReminderServiceProvider);
    final schedRes = enabled
        ? await reminderService.reschedule()
        : await reminderService.cancelAll();

    schedRes.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return schedRes;
  }

  /// Triggers an immediate push/pull sync cycle and returns [SyncSummary].
  Future<Result<SyncSummary>> syncNow() async {
    state = const AsyncLoading();
    final res = await ref.read(syncServiceProvider).syncNow(manual: true);
    res.fold(
      onSuccess: (_) => state = const AsyncData(null),
      onFailure: (f) => state = AsyncError(f, StackTrace.current),
    );
    return res;
  }
}

/// Provides [SettingsNotifier].
final settingsCommandProvider = AsyncNotifierProvider<SettingsNotifier, void>(
  SettingsNotifier.new,
);

/// Provides [LogoutPolicy] wired to connectivity, sync, reminders, and auth.
final logoutPolicyProvider = Provider<LogoutPolicy>((ref) {
  return LogoutPolicy(
    isConnected: () => ref.read(connectivityCheckerProvider).isConnected(),
    getPendingCount: () async {
      final uid = ref.read(currentUserProvider)?.uid;
      if (uid == null) return 0;
      return ref.read(syncServiceProvider).watchPendingCount(uid).first;
    },
    syncNow: () => ref.read(syncServiceProvider).syncNow(manual: true),
    cancelReminders: () => ref.read(breakReminderServiceProvider).cancelAll(),
    stopSync: () => ref.read(syncServiceProvider).stop(),
    signOut: () => ref.read(authRepositoryProvider).signOut(),
  );
});

/// Provides [AccountDeletionService] wired to all 7 remote REST collections,
/// local Drift cleanup, notifications, and Firebase Auth deletion.
final accountDeletionServiceProvider = Provider<AccountDeletionService>((ref) {
  final client = ref.watch(firestoreRestClientProvider);
  final db = ref.watch(appDatabaseProvider);

  return AccountDeletionService(
    cancelNotifications: () =>
        ref.read(breakReminderServiceProvider).cancelAll(),
    stopSync: () => ref.read(syncServiceProvider).stop(),
    remoteCollectionsForUid: (uid) => {
      'routine_items': () =>
          RoutineItemRemoteSource(client: client, uid: uid).deleteAll(),
      'routines': () =>
          RoutineRemoteSource(client: client, uid: uid).deleteAll(),
      'pain_entries': () =>
          PainEntryRemoteSource(client: client, uid: uid).deleteAll(),
      'break_schedules': () =>
          BreakScheduleRemoteSource(client: client, uid: uid).deleteAll(),
      'session_logs': () =>
          SessionLogRemoteSource(client: client, uid: uid).deleteAll(),
      'favourites': () =>
          FavouriteRemoteSource(client: client, uid: uid).deleteAll(),
      'profile': () =>
          ProfileRemoteSource(client: client, uid: uid).deleteAll(),
    },
    deleteLocalUserData: db.deleteAllForUser,
    deleteAuthAccount: () =>
        ref.read(authRepositoryProvider).deleteFirebaseAccount(),
    reauthenticate: (password) =>
        ref.read(authRepositoryProvider).reauthenticate(password),
    signOut: () => ref.read(authRepositoryProvider).signOut(),
  );
});

/// UI state for logout and permanent account deletion commands.
class AccountActionState {
  /// Creates an [AccountActionState].
  const AccountActionState({
    this.isBusy = false,
    this.progressLabel,
    this.failure,
    this.needsPasswordReauth = false,
  });

  /// Whether a logout or account deletion flow is currently running.
  final bool isBusy;

  /// Human-readable description of the active step.
  final String? progressLabel;

  /// Latest failure, if any.
  final AppFailure? failure;

  /// True when Firebase returned `requires-recent-login` during account deletion.
  final bool needsPasswordReauth;
}

/// Command notifier executing logout and permanent account deletion while
/// invalidating user-scoped Riverpod providers on completion.
class AccountCommandNotifier extends Notifier<AccountActionState> {
  @override
  AccountActionState build() => const AccountActionState();

  /// Clears any previous error banner or re-authentication flag.
  void clearError() {
    state = const AccountActionState();
  }

  /// Runs [LogoutPolicy.execute] and invalidates user-scoped providers on completion.
  Future<LogoutOutcome> logout({bool confirmOfflinePending = false}) async {
    state = const AccountActionState(
      isBusy: true,
      progressLabel: 'Signing out...',
    );

    final outcome = await ref.read(logoutPolicyProvider).execute(
          confirmOfflinePending: confirmOfflinePending,
          onProgress: (step) {
            final label = switch (step) {
              LogoutStep.idle => 'Preparing...',
              LogoutStep.syncingPendingChanges =>
                'Syncing your latest changes...',
              LogoutStep.cleaningUp => 'Cancelling reminders...',
              LogoutStep.signingOut => 'Signing out...',
            };
            state = AccountActionState(isBusy: true, progressLabel: label);
          },
        );

    switch (outcome) {
      case LogoutCompleted():
        _invalidateUserScopedProviders();
        state = const AccountActionState();
      case LogoutNeedsOfflineConfirmation():
        state = const AccountActionState();
      case LogoutFailed(:final failure):
        state = AccountActionState(failure: failure);
    }

    return outcome;
  }

  /// Permanently deletes the signed-in user's remote data, local data, and
  /// Firebase Auth account.
  Future<Result<void>> deleteAccount({String? password}) async {
    final uid = ref.read(currentUserProvider)?.uid;
    if (uid == null || uid.isEmpty) {
      const failure = UnauthorizedFailure();
      state = const AccountActionState(failure: failure);
      return const Failure(failure);
    }

    state = const AccountActionState(
      isBusy: true,
      progressLabel: 'Preparing...',
    );

    final res = await ref.read(accountDeletionServiceProvider).deleteAccount(
          uid: uid,
          password: password,
          onProgress: (step) {
            state = AccountActionState(
              isBusy: true,
              progressLabel: step.label,
            );
          },
        );

    res.fold(
      onSuccess: (_) {
        _invalidateUserScopedProviders();
        state = const AccountActionState();
      },
      onFailure: (failure) {
        state = AccountActionState(
          failure: failure,
          needsPasswordReauth: failure is RequiresRecentLoginFailure,
        );
      },
    );
    return res;
  }

  void _invalidateUserScopedProviders() {
    ref.invalidate(painEntriesProvider);
    ref.invalidate(insightsPainEntriesProvider);
    ref.invalidate(latestPainPerAreaProvider);
    ref.invalidate(routineLibraryProvider);
    ref.invalidate(routineSummariesProvider);
    ref.invalidate(breaksProvider);
    ref.invalidate(sessionsProvider);
    ref.invalidate(favouritesProvider);
    ref.invalidate(profileProvider);
    ref.invalidate(userProfileProvider);
    ref.invalidate(onboardingProvider);
  }
}

/// Provides [AccountCommandNotifier].
final accountCommandProvider =
    NotifierProvider<AccountCommandNotifier, AccountActionState>(
  AccountCommandNotifier.new,
);
