import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/favourite_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/presentation/body_map/body_map_screen.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/presentation/breaks/break_schedule_form.dart';
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/presentation/onboarding/onboarding_screen.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/presentation/routines/routine_builder_screen.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../../helpers/fake_notification_gateway.dart';

class _MockPainRepository extends Mock implements PainRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockExerciseRepository extends Mock implements ExerciseRepository {}

class _MockBreakRepository extends Mock implements BreakRepository {}

class _MockFavouriteRepository extends Mock implements FavouriteRepository {}

class _MockSyncService extends Mock implements SyncService {}

class _MockBreakReminderService extends Mock implements BreakReminderService {}

void main() {
  final now = DateTime.utc(2026, 5, 10, 9, 0);
  const user = AuthUser(uid: 'u1', email: 'alex@suva.app', displayName: 'Alex');

  final sampleProfile = UserProfile(
    uid: 'u1',
    userId: 'u1',
    createdAt: now,
    updatedAt: now,
    isDeleted: false,
    syncStatus: 'synced',
    syncAttempts: 0,
    lastError: null,
    displayName: 'Alex',
    workType: 'desk',
    painAreasJson: '["neck"]',
    darkModePref: 'system',
    remindersEnabled: true,
    disclaimerAcceptedAt: now,
  );

  late _MockPainRepository painRepo;
  late _MockRoutineRepository routineRepo;
  late _MockExerciseRepository exerciseRepo;
  late _MockBreakRepository breakRepo;
  late _MockFavouriteRepository favRepo;
  late _MockSyncService syncService;
  late _MockBreakReminderService reminderService;
  late FakeNotificationGateway gateway;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    painRepo = _MockPainRepository();
    routineRepo = _MockRoutineRepository();
    exerciseRepo = _MockExerciseRepository();
    breakRepo = _MockBreakRepository();
    favRepo = _MockFavouriteRepository();
    syncService = _MockSyncService();
    reminderService = _MockBreakReminderService();
    gateway = FakeNotificationGateway();

    when(
      () => painRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Success('p_1'));

    when(
      () => breakRepo.create(
        label: any(named: 'label'),
        intervalMinutes: any(named: 'intervalMinutes'),
        startMinuteOfDay: any(named: 'startMinuteOfDay'),
        endMinuteOfDay: any(named: 'endMinuteOfDay'),
        daysMask: any(named: 'daysMask'),
        routineId: any(named: 'routineId'),
        enabled: any(named: 'enabled'),
      ),
    ).thenAnswer((_) async => const Success('b_1'));

    when(
      () => routineRepo.create(
        name: any(named: 'name'),
        targetArea: any(named: 'targetArea'),
        level: any(named: 'level'),
        description: any(named: 'description'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async => const Success('r_1'));

    when(
      () => routineRepo.watchAll(
        query: any(named: 'query'),
        targetArea: any(named: 'targetArea'),
        maxDurationSeconds: any(named: 'maxDurationSeconds'),
      ),
    ).thenAnswer((_) => Stream.value(const []));

    when(() => exerciseRepo.watchAll())
        .thenAnswer((_) => Stream.value(const []));
    when(() => breakRepo.getEnabled()).thenAnswer((_) async => const []);
    when(() => reminderService.reschedule())
        .thenAnswer((_) async => const Success(null));
    when(() => syncService.syncNow(manual: any(named: 'manual'))).thenAnswer(
      (_) async => const Success(
        SyncSummary(
          pushed: 0,
          pulled: 0,
          conflictsResolved: 0,
          failed: 0,
          duration: Duration.zero,
        ),
      ),
    );
  });

  group('Responsive layout matrix (320x568, 360x640, 412x915, 800x1280 x 1.0/1.5/2.0)',
      () {
    const sizes = [
      Size(320, 568),
      Size(360, 640),
      Size(412, 915),
      Size(800, 1280),
    ];
    const scales = [1.0, 1.5, 2.0];

    testWidgets('all main screens fit without overflow across sizes and scales',
        (tester) async {
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final screens = <Widget>[
        const BodyMapScreen(),
        const RoutinesScreen(),
        const BreaksScreen(),
        const InsightsScreen(),
        const ProfileScreen(),
        const OnboardingScreen(),
      ];

      for (final size in sizes) {
        for (final scale in scales) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.textScaleFactorTestValue = scale;

          for (var idx = 0; idx < screens.length; idx++) {
            await tester.pumpWidget(
              ProviderScope(
                key: ValueKey('resp_${size.width}_${scale}_$idx'),
                overrides: [
                  clockProvider.overrideWithValue(() => now),
                  currentUserProvider.overrideWithValue(user),
                  painRepositoryProvider.overrideWithValue(painRepo),
                  routineRepositoryProvider.overrideWithValue(routineRepo),
                  exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
                  breakRepositoryProvider.overrideWithValue(breakRepo),
                  favouriteRepositoryProvider.overrideWithValue(favRepo),
                  syncServiceProvider.overrideWithValue(syncService),
                  syncStatusProvider.overrideWith(
                    (_) => Stream.value(const SyncStatus.synced(null)),
                  ),
                  lastSyncedAtProvider.overrideWith((_) => Stream.value(now)),
                  pendingCountProvider.overrideWith((_) => Stream.value(0)),
                  failedCountProvider.overrideWith((_) => Stream.value(0)),
                  painEntriesProvider.overrideWith((_) => Stream.value(const [])),
                  insightsPainEntriesProvider
                      .overrideWith((_) => Stream.value(const [])),
                  latestPainPerAreaProvider
                      .overrideWith((_) => Stream.value(const {})),
                  routineLibraryProvider
                      .overrideWith((_) => Stream.value(const [])),
                  routineSummariesProvider
                      .overrideWith((_) => Stream.value(const [])),
                  favouritesProvider
                      .overrideWith((_, _) => Stream.value(const [])),
                  breaksProvider.overrideWith((_) => Stream.value(const [])),
                  sessionsProvider.overrideWith((_) => Stream.value(const [])),
                  breakTickerProvider.overrideWith((_) => Stream.value(now)),
                  profileProvider.overrideWith((_) => Stream.value(sampleProfile)),
                  userProfileProvider
                      .overrideWith((_) => Stream.value(sampleProfile)),
                  notificationGatewayProvider.overrideWithValue(gateway),
                  breakReminderServiceProvider
                      .overrideWithValue(reminderService),
                ],
                child: MaterialApp(
                  theme: SuvaTheme.light(),
                  home: Scaffold(body: screens[idx]),
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        }
      }
    });
  });

  group('Double-tap guards on primary save actions', () {
    testWidgets('LogPainBottomSheet guards rapid double tap on Save',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            painRepositoryProvider.overrideWithValue(painRepo),
            clockProvider.overrideWithValue(() => now),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const Scaffold(
              body: LogPainBottomSheet(zone: BodyMapZone.neck),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Stiff'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stiff'));
      await tester.pump();

      final saveBtn = find.text('Save entry');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.tap(saveBtn, warnIfMissed: false); // immediate second tap
      await tester.pumpAndSettle();

      verify(
        () => painRepo.create(
          bodyArea: any(named: 'bodyArea'),
          side: any(named: 'side'),
          painLevel: any(named: 'painLevel'),
          painType: any(named: 'painType'),
          note: any(named: 'note'),
          loggedAt: any(named: 'loggedAt'),
        ),
      ).called(1);
    });

    testWidgets('BreakScheduleForm guards rapid double tap on Save schedule',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            breakRepositoryProvider.overrideWithValue(breakRepo),
            routineRepositoryProvider.overrideWithValue(routineRepo),
            breaksProvider.overrideWith((_) => Stream.value(const [])),
            routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
            profileProvider.overrideWith((_) => Stream.value(sampleProfile)),
            notificationGatewayProvider.overrideWithValue(gateway),
            breakReminderServiceProvider.overrideWithValue(reminderService),
            clockProvider.overrideWithValue(() => now),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const Scaffold(body: BreakScheduleForm()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'Workday');
      await tester.pump();

      final saveBtn = find.text('Save schedule');
      await tester.ensureVisible(saveBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveBtn);
      await tester.tap(saveBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      verify(
        () => breakRepo.create(
          label: 'Workday',
          intervalMinutes: 45,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 0x1F,
          routineId: null,
          enabled: true,
        ),
      ).called(1);
    });

    testWidgets('RoutineBuilderScreen guards rapid double tap on Save',
        (tester) async {
      when(() => exerciseRepo.watchAll()).thenAnswer(
        (_) => Stream.value([
          const ExercisesTableData(
            id: 'ex1',
            name: 'Chin Tuck',
            bodyArea: 'neck',
            instructions: 'Tuck chin.',
            durationSeconds: 30,
            difficulty: 'beginner',
            illustrationKey: 'neck_chin_tuck',
            safetyNote: 'Stay gentle.',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ]),
      );

      final router = GoRouter(
        initialLocation: '/routine-builder',
        routes: [
          GoRoute(
            path: '/routine-builder',
            builder: (_, _) => const RoutineBuilderScreen(),
          ),
          GoRoute(
            path: '/routine/:id',
            builder: (_, _) => const Scaffold(body: Text('Created Routine')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            routineRepositoryProvider.overrideWithValue(routineRepo),
            exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
          ],
          child: MaterialApp.router(
            theme: SuvaTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, 'My Neck Flow');
      await tester.pump();

      await tester.scrollUntilVisible(
        find.text('Add exercise'),
        200,
        scrollable: find.byType(Scrollable).first,
        continuous: true,
      );
      await tester.ensureVisible(find.text('Add exercise'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add exercise'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(CheckboxListTile).first);
      await tester.pump();
      await tester.tap(find.text('Add (1)'));
      await tester.pumpAndSettle();

      final saveBtn = find.widgetWithText(TextButton, 'Save');
      await tester.tap(saveBtn);
      await tester.tap(saveBtn, warnIfMissed: false);
      await tester.pumpAndSettle();

      verify(
        () => routineRepo.create(
          name: 'My Neck Flow',
          targetArea: 'neck',
          level: 'beginner',
          description: any(named: 'description'),
          items: any(named: 'items'),
        ),
      ).called(1);
    });
  });
}

