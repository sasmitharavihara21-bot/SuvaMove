import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart' as local_sync;
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/data/sync/sync_trigger.dart';
import 'package:suvamove/presentation/auth/login_screen.dart';
import 'package:suvamove/presentation/auth/register_screen.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/seed_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../helpers/fake_notification_gateway.dart';
import '../helpers/pump_helpers.dart';

class _FakeConnectivity implements ConnectivityChecker {
  @override
  Future<bool> isConnected() async => false;

  @override
  Stream<bool> get onConnectivityChanged => Stream<bool>.value(false);
}

class _MockSyncService extends Mock implements SyncService {}

SyncService _createNoOpSyncService() {
  final mock = _MockSyncService();
  when(() => mock.start(any())).thenAnswer((_) async {});
  when(() => mock.stop()).thenReturn(null);
  when(() => mock.dispose()).thenAnswer((_) async {});
  when(() => mock.statusStream).thenAnswer((_) => const Stream.empty());
  when(() => mock.currentStatus).thenReturn(const SyncStatus.offline());
  when(() => mock.watchPendingCount(any()))
      .thenAnswer((_) => Stream<int>.value(0));
  return mock;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('redirects unauthenticated user to /login and allows /register',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => Stream.value(null)),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
          profileProvider.overrideWith((ref) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          lastSyncedAtProvider
              .overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.offline())),
          notificationGatewayProvider
              .overrideWithValue(FakeNotificationGateway()),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          seedProvider.overrideWith(
            (ref) async => const Success(
              SeedSummary(
                insertedExercises: 0,
                updatedExercises: 0,
                skippedExercises: 0,
                insertedRoutines: 0,
                updatedRoutines: 0,
                insertedRoutineItems: 0,
                updatedRoutineItems: 0,
              ),
            ),
          ),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);

    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.byType(RegisterScreen), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('redirects authenticated user without disclaimer to /onboarding',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 1, 1);
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: local_sync.SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: '[]',
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: null,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          connectivityCheckerProvider.overrideWithValue(_FakeConnectivity()),
          syncServiceProvider.overrideWithValue(_createNoOpSyncService()),
          lastSyncedAtProvider.overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.offline())),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
          routineLibraryProvider.overrideWith((ref) => Stream.value(const [])),
          routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          profileProvider.overrideWith((ref) => Stream.value(profile)),
          notificationGatewayProvider
              .overrideWithValue(FakeNotificationGateway()),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          seedProvider.overrideWith(
            (ref) async => const Success(
              SeedSummary(
                insertedExercises: 0,
                updatedExercises: 0,
                skippedExercises: 0,
                insertedRoutines: 0,
                updatedRoutines: 0,
                insertedRoutineItems: 0,
                updatedRoutineItems: 0,
              ),
            ),
          ),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          userProfileProvider.overrideWith((ref) => Stream.value(profile)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(OnboardingScreen), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('redirects authenticated user with accepted disclaimer to /body',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 1, 1);
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: local_sync.SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: '[]',
      darkModePref: 'system',
      remindersEnabled: true,
      disclaimerAcceptedAt: now,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          connectivityCheckerProvider.overrideWithValue(_FakeConnectivity()),
          syncServiceProvider.overrideWithValue(_createNoOpSyncService()),
          lastSyncedAtProvider.overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.offline())),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
          routineLibraryProvider.overrideWith((ref) => Stream.value(const [])),
          routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          notificationGatewayProvider
              .overrideWithValue(FakeNotificationGateway()),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          seedProvider.overrideWith(
            (ref) async => const Success(
              SeedSummary(
                insertedExercises: 0,
                updatedExercises: 0,
                skippedExercises: 0,
                insertedRoutines: 0,
                updatedRoutines: 0,
                insertedRoutineItems: 0,
                updatedRoutineItems: 0,
              ),
            ),
          ),
          profileProvider.overrideWith((ref) => Stream.value(profile)),
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          userProfileProvider.overrideWith((ref) => Stream.value(profile)),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(BodyMapScreen), findsOneWidget);

    await disposeApp(tester);
  });

  testWidgets('shows loading splash while auth stream is resolving',
      (tester) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final controller = StreamController<AuthUser?>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authStateProvider.overrideWith((ref) => controller.stream),
          userProfileProvider.overrideWith((ref) => Stream.value(null)),
          profileProvider.overrideWith((ref) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          lastSyncedAtProvider
              .overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.offline())),
          notificationGatewayProvider
              .overrideWithValue(FakeNotificationGateway()),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          seedProvider.overrideWith(
            (ref) async => const Success(
              SeedSummary(
                insertedExercises: 0,
                updatedExercises: 0,
                skippedExercises: 0,
                insertedRoutines: 0,
                updatedRoutines: 0,
                insertedRoutineItems: 0,
                updatedRoutineItems: 0,
              ),
            ),
          ),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Loading SuvaMove'), findsOneWidget);

    await disposeApp(tester);
  });
}
