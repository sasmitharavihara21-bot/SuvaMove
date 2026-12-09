import 'package:flutter/material.dart';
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
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/seed_provider.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../../helpers/fake_notification_gateway.dart';
import '../../helpers/pump_helpers.dart';

class _FakeConnectivity implements ConnectivityChecker {
  @override
  Future<bool> isConnected() async => true;

  @override
  Stream<bool> get onConnectivityChanged => Stream<bool>.value(true);
}

class _MockSyncService extends Mock implements SyncService {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets('HomeShell 4 tabs + FAB fit 360x640 at 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final mockSync = _MockSyncService();
    when(() => mockSync.start(any())).thenAnswer((_) async {});
    when(() => mockSync.stop()).thenReturn(null);
    when(() => mockSync.dispose()).thenAnswer((_) async {});
    when(() => mockSync.statusStream).thenAnswer((_) => const Stream.empty());
    when(() => mockSync.currentStatus).thenReturn(const SyncStatus.synced(null));

    final now = DateTime.utc(2026, 1, 1);
    const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');
    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: local_sync.SyncStatus.synced.value,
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
          syncServiceProvider.overrideWithValue(mockSync),
          lastSyncedAtProvider.overrideWith((ref) => Stream<DateTime?>.value(null)),
          pendingCountProvider.overrideWith((ref) => Stream<int>.value(0)),
          syncStatusProvider
              .overrideWith((ref) => Stream.value(const SyncStatus.synced(null))),
          painEntriesProvider.overrideWith((ref) => Stream.value(const [])),
          insightsPainEntriesProvider
              .overrideWith((ref) => Stream.value(const [])),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
          routineLibraryProvider.overrideWith((ref) => Stream.value(const [])),
          routineSummariesProvider.overrideWith((ref) => Stream.value(const [])),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
          routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          breaksProvider.overrideWith((ref) => Stream.value(const [])),
          sessionsProvider.overrideWith((ref) => Stream.value(const [])),
          breakTickerProvider.overrideWith((ref) => Stream.value(now)),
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
        child: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
          child: const SuvaMoveApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Body'), findsOneWidget);
    expect(find.text('Routines'), findsOneWidget);
    expect(find.text('Breaks'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.bySemanticsLabel('Quick Reset'), findsOneWidget);

    await tester.tap(find.text('Routines'));
    await tester.pumpAndSettle();
    expect(find.byType(RoutinesScreen), findsOneWidget);

    await tester.tap(find.text('Breaks'));
    await tester.pumpAndSettle();
    expect(find.byType(BreaksScreen), findsOneWidget);

    await tester.tap(find.text('Insights'));
    await tester.pumpAndSettle();
    expect(find.byType(InsightsScreen), findsOneWidget);

    await disposeApp(tester);
  });
}
