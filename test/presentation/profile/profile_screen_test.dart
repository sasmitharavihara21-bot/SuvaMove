import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/profile_repository.dart';
import 'package:suvamove/data/services/account_deletion_service.dart';
import 'package:suvamove/data/services/logout_policy.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/profile_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/theme_provider.dart';

import '../../helpers/fake_notification_gateway.dart';

class _MockProfileRepository extends Mock implements ProfileRepository {}

class _MockSyncService extends Mock implements SyncService {}

class _MockBreakReminderService extends Mock implements BreakReminderService {}

void main() {
  final now = DateTime.utc(2026, 5, 10, 9, 0);
  const user = AuthUser(uid: 'u1', email: 'alex@suva.app', displayName: 'Alex');

  late _MockProfileRepository profileRepo;
  late _MockSyncService syncService;
  late _MockBreakReminderService reminderService;
  late FakeNotificationGateway gateway;

  UserProfile makeProfile({
    String displayName = 'Alex',
    String workType = 'desk',
    String darkModePref = 'system',
    bool remindersEnabled = true,
  }) {
    return UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      displayName: displayName,
      workType: workType,
      painAreasJson: '["neck"]',
      darkModePref: darkModePref,
      remindersEnabled: remindersEnabled,
      disclaimerAcceptedAt: now,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    profileRepo = _MockProfileRepository();
    syncService = _MockSyncService();
    reminderService = _MockBreakReminderService();
    gateway = FakeNotificationGateway();

    when(() => profileRepo.updateDisplayName(any()))
        .thenAnswer((_) async => const Success(null));
    when(() => profileRepo.updateWorkType(any()))
        .thenAnswer((_) async => const Success(null));
    when(() => profileRepo.updatePainAreas(any()))
        .thenAnswer((_) async => const Success(null));
    when(() => profileRepo.updateDarkModePref(any()))
        .thenAnswer((_) async => const Success(null));
    when(() => profileRepo.updateRemindersEnabled(any()))
        .thenAnswer((_) async => const Success(null));

    when(() => reminderService.reschedule())
        .thenAnswer((_) async => const Success(null));
    when(() => reminderService.cancelAll())
        .thenAnswer((_) async => const Success(null));

    when(() => syncService.syncNow(manual: any(named: 'manual'))).thenAnswer(
      (_) async => const Success(
        SyncSummary(
          pushed: 2,
          pulled: 1,
          conflictsResolved: 0,
          failed: 0,
          duration: Duration.zero,
        ),
      ),
    );
  });

  testWidgets(
      'ProfileScreen edits profile, switches theme & reminders, runs sync, shows credits, and fits 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    gateway.permissionStatus = NotificationPermissionStatus.denied;

    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWithValue(user),
        profileProvider.overrideWith((_) => Stream.value(makeProfile())),
        userProfileProvider.overrideWith((_) => Stream.value(makeProfile())),
        profileRepositoryProvider.overrideWithValue(profileRepo),
        syncServiceProvider.overrideWithValue(syncService),
        syncStatusProvider
            .overrideWith((_) => Stream.value(const SyncStatus.synced(null))),
        lastSyncedAtProvider.overrideWith((_) => Stream.value(now)),
        pendingCountProvider.overrideWith((_) => Stream.value(2)),
        failedCountProvider.overrideWith((_) => Stream.value(0)),
        notificationGatewayProvider.overrideWithValue(gateway),
        breakReminderServiceProvider.overrideWithValue(reminderService),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (_, ref, _) {
            final mode = ref.watch(themeModeProvider);
            return MaterialApp(
              theme: SuvaTheme.light(),
              darkTheme: SuvaTheme.dark(),
              themeMode: mode,
              home: const ProfileScreen(),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    // Edit name dialog
    await tester.scrollUntilVisible(
      find.text('Edit name'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Edit name'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit name'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'Alex Suva');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    verify(() => profileRepo.updateDisplayName('Alex Suva')).called(1);

    // Theme mode switch -> Dark updates themeModeProvider & SharedPreferences
    await tester.scrollUntilVisible(
      find.text('Dark'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Dark'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(container.read(themeModeProvider), ThemeMode.dark);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(kDarkModePrefStorageKey), 'dark');
    verify(() => profileRepo.updateDarkModePref('dark')).called(1);

    // Blocked permission message + reminders toggle cancels reminders
    await tester.scrollUntilVisible(
      find.text('Break reminders'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(
      find.textContaining('Notifications are currently blocked'),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Notifications are currently blocked'),
      findsOneWidget,
    );
    final remindersSwitch = find.descendant(
      of: find.bySemanticsLabel('Break reminders'),
      matching: find.byType(Switch),
    );
    await tester.ensureVisible(remindersSwitch);
    await tester.pumpAndSettle();
    await tester.tap(remindersSwitch);
    await tester.pumpAndSettle();
    verify(() => reminderService.cancelAll()).called(1);

    // Sync now shows "Synced 3 changes"
    await tester.scrollUntilVisible(
      find.text('Sync now'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Sync now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    expect(find.text('Synced 3 changes'), findsOneWidget);

    // Credits dialog
    await tester.scrollUntilVisible(
      find.text('View credits'),
      150,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('View credits'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('View credits'));
    await tester.pumpAndSettle();
    expect(find.text('Illustration credits'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets(
      'ProfileScreen handles offline logout warning and Delete account DELETE guard + requires-recent-login + retry',
      (tester) async {
    String? currentRoute;
    var offlineLogoutCalls = 0;
    var requireRecentLogin = true;
    var failDeletion = true;

    final fakeLogoutPolicy = LogoutPolicy(
      isConnected: () async => false,
      getPendingCount: () async => 2,
      syncNow: () async => const Failure(NetworkFailure()),
      cancelReminders: () async => const Success(null),
      stopSync: () {},
      signOut: () async {
        offlineLogoutCalls++;
        return const Success(null);
      },
    );

    final fakeDeletionService = AccountDeletionService(
      cancelNotifications: () async => const Success(null),
      stopSync: () {},
      remoteCollectionsForUid: (_) => {
        'profile': () async => failDeletion
            ? const Failure(NetworkFailure(message: 'Network drop'))
            : const Success(1),
      },
      deleteLocalUserData: (_) async {},
      deleteAuthAccount: () async => requireRecentLogin
          ? const Failure(RequiresRecentLoginFailure())
          : const Success(null),
      reauthenticate: (_) async {
        requireRecentLogin = false;
        return const Success(null);
      },
      signOut: () async => const Success(null),
    );

    final router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => const ProfileScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (_, state) {
            currentRoute = state.uri.toString();
            return const Scaffold(body: Text('Login Screen'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(user),
          profileProvider.overrideWith((_) => Stream.value(makeProfile())),
          userProfileProvider.overrideWith((_) => Stream.value(makeProfile())),
          profileRepositoryProvider.overrideWithValue(profileRepo),
          syncServiceProvider.overrideWithValue(syncService),
          syncStatusProvider
              .overrideWith((_) => Stream.value(const SyncStatus.offline())),
          lastSyncedAtProvider.overrideWith((_) => Stream.value(null)),
          pendingCountProvider.overrideWith((_) => Stream.value(2)),
          failedCountProvider.overrideWith((_) => Stream.value(0)),
          notificationGatewayProvider.overrideWithValue(gateway),
          breakReminderServiceProvider.overrideWithValue(reminderService),
          logoutPolicyProvider.overrideWithValue(fakeLogoutPolicy),
          accountDeletionServiceProvider.overrideWithValue(fakeDeletionService),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );

    // 1. Delete account dialog: button disabled until DELETE typed
    await tester.scrollUntilVisible(
      find.text('Delete account'),
      200,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Delete account'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();

    FilledButton deleteBtn() => tester.widget<FilledButton>(
          find.byType(FilledButton).last,
        );
    expect(deleteBtn().onPressed, isNull);

    await tester.enterText(find.byType(TextFormField).first, 'delete');
    await tester.pump();
    expect(deleteBtn().onPressed, isNull); // must be uppercase DELETE

    await tester.enterText(find.byType(TextFormField).first, 'DELETE');
    await tester.pump();
    expect(deleteBtn().onPressed, isNotNull);

    // First attempt fails with Network drop -> stays on dialog with Retry
    await tester.tap(find.byType(FilledButton).last);
    await tester.pumpAndSettle();
    expect(find.text('Network drop'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(currentRoute, isNull);

    // Second attempt hits RequiresRecentLoginFailure -> reveals password field
    failDeletion = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm your password'), findsOneWidget);
    expect(deleteBtn().onPressed, isNull);

    // Enter password and retry -> succeeds and navigates to /login
    await tester.enterText(find.byType(TextFormField).last, 'Secret123');
    await tester.pump();
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(currentRoute, '/login');

    // Navigate back to /profile to test offline logout warning flow
    currentRoute = null;
    router.go('/profile');
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Log out'),
      200,
      scrollable: scrollable,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    // Confirm first dialog
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();

    // Offline warning appears
    expect(
      find.textContaining('You have 2 changes that are not synced yet.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Log out anyway'));
    await tester.pumpAndSettle();
    expect(offlineLogoutCalls, 1);
    expect(currentRoute, '/login');
  });
}
