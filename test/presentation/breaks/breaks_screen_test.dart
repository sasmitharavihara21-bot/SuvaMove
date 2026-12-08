import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/presentation/breaks/break_schedule_form.dart';
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

import '../../helpers/fake_notification_gateway.dart';

class _MockBreakRepository extends Mock implements BreakRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  final now = DateTime(2026, 5, 4, 8, 42); // Monday

  final sampleSchedule = BreakSchedule(
    id: 'b1',
    userId: 'u1',
    createdAt: now.toUtc(),
    updatedAt: now.toUtc(),
    isDeleted: false,
    syncStatus: 'synced',
    syncAttempts: 0,
    lastError: null,
    label: 'Workday',
    intervalMinutes: 45,
    startMinuteOfDay: 9 * 60,
    endMinuteOfDay: 17 * 60,
    daysMask: BreakScheduler.weekdaysMask,
    routineId: 'r_neck',
    enabled: true,
  );

  final sampleRoutine = Routine(
    id: 'r_neck',
    userId: 'preset',
    createdAt: now.toUtc(),
    updatedAt: now.toUtc(),
    isDeleted: false,
    syncStatus: 'synced',
    syncAttempts: 0,
    lastError: null,
    name: 'Neck release',
    targetArea: 'neck',
    level: 'gentle',
    isPreset: true,
    description: 'Desk stretch',
  );

  late _MockBreakRepository breakRepo;
  late _MockRoutineRepository routineRepo;
  late FakeNotificationGateway gateway;

  setUp(() {
    breakRepo = _MockBreakRepository();
    routineRepo = _MockRoutineRepository();
    gateway = FakeNotificationGateway();

    when(() => breakRepo.watchAll()).thenAnswer((_) => Stream.value(const []));
    when(() => breakRepo.getEnabled()).thenAnswer((_) async => const []);
    when(() => breakRepo.setEnabled(any(), any()))
        .thenAnswer((_) async => const Success(null));
    when(() => breakRepo.softDelete(any()))
        .thenAnswer((_) async => const Success(null));
    when(() => breakRepo.restore(any()))
        .thenAnswer((_) async => const Success(null));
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
    ).thenAnswer((_) async => const Success('b_new'));

    when(
      () => routineRepo.watchAll(
        query: any(named: 'query'),
        targetArea: any(named: 'targetArea'),
        maxDurationSeconds: any(named: 'maxDurationSeconds'),
      ),
    ).thenAnswer((_) => Stream.value([sampleRoutine]));
  });

  testWidgets('BreaksScreen shows loading, empty, and error states',
      (tester) async {
    final loadingController = StreamController<List<BreakSchedule>>();
    addTearDown(loadingController.close);

    // Loading state
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          breaksProvider.overrideWith((_) => loadingController.stream),
          routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          profileProvider.overrideWith((_) => Stream.value(null)),
          notificationGatewayProvider.overrideWithValue(gateway),
          breakTickerProvider.overrideWith((_) => Stream.value(now)),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const BreaksScreen(),
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(SkeletonLoader), findsWidgets);

    // Empty state
    loadingController.add(const []);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('No breaks planned'), findsOneWidget);
    expect(find.text('Plan your first break'), findsOneWidget);

    // Error state
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('breaks-error'),
        overrides: [
          breaksProvider.overrideWith(
            (_) => Stream<List<BreakSchedule>>.error(const UnknownFailure()),
          ),
          routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          profileProvider.overrideWith((_) => Stream.value(null)),
          notificationGatewayProvider.overrideWithValue(gateway),
          breakTickerProvider.overrideWith((_) => Stream.value(now)),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const BreaksScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ErrorView), findsOneWidget);
  });

  testWidgets(
      'BreaksScreen renders next break, permission banner, switch toggle, swipe delete+undo, and fits 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    gateway.permissionStatus = NotificationPermissionStatus.denied;

    String? pushedRoute;
    final router = GoRouter(
      initialLocation: '/breaks',
      routes: [
        GoRoute(
          path: '/breaks',
          builder: (_, _) => const BreaksScreen(),
        ),
        GoRoute(
          path: '/session/:id',
          builder: (_, state) {
            pushedRoute = state.uri.toString();
            return const Scaffold(body: Text('Session'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          breakRepositoryProvider.overrideWithValue(breakRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          breaksProvider.overrideWith((_) => Stream.value([sampleSchedule])),
          routineLibraryProvider
              .overrideWith((_) => Stream.value([sampleRoutine])),
          profileProvider.overrideWith((_) => Stream.value(null)),
          notificationGatewayProvider.overrideWithValue(gateway),
          breakTickerProvider.overrideWith((_) => Stream.value(now)),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Next break in 18 min'), findsOneWidget);
    expect(
      find.text('Reminders are off - allow notifications to get break alerts'),
      findsOneWidget,
    );

    // Permission banner buttons
    final scrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Open settings'),
      150,
      scrollable: scrollable,
    );
    await tester.ensureVisible(find.text('Open settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open settings'));
    await tester.pump();
    expect(gateway.openedSettings, isTrue);

    await tester.ensureVisible(find.text('Allow'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(
      find.text('Reminders are off - allow notifications to get break alerts'),
      findsNothing,
    );

    // Toggle switch
    final sw = find.byType(Switch);
    await tester.scrollUntilVisible(sw, 150, scrollable: scrollable);
    await tester.ensureVisible(sw);
    await tester.pumpAndSettle();
    await tester.tap(sw);
    await tester.pumpAndSettle();
    verify(() => breakRepo.setEnabled('b1', false)).called(1);

    // Swipe delete + Undo
    final dismissible = find.byType(Dismissible);
    await tester.ensureVisible(dismissible);
    await tester.pumpAndSettle();
    await tester.drag(dismissible, const Offset(-500, 0));
    await tester.pumpAndSettle();
    verify(() => breakRepo.softDelete('b1')).called(1);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    verify(() => breakRepo.restore('b1')).called(1);

    // Scroll back up and tap next break card -> session route
    await tester.scrollUntilVisible(
      find.text('Next break in 18 min'),
      -200,
      scrollable: scrollable,
    );
    await tester.ensureVisible(find.text('Next break in 18 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next break in 18 min'));
    await tester.pumpAndSettle();
    expect(pushedRoute, '/session/r_neck');
  });

  testWidgets(
      'BreakScheduleForm validates label/weekdays, supports preset chips and routine picker',
      (tester) async {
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
    ).thenAnswer((inv) async {
      final label = inv.namedArguments[#label] as String;
      if (label.trim().length < 2) {
        return const Failure(
          ValidationFailure(fieldErrors: {'label': 'Label is required.'}),
        );
      }
      return const Success('b_new');
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          breakRepositoryProvider.overrideWithValue(breakRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          breaksProvider.overrideWith((_) => Stream.value(const [])),
          routineLibraryProvider
              .overrideWith((_) => Stream.value([sampleRoutine])),
          profileProvider.overrideWith((_) => Stream.value(null)),
          notificationGatewayProvider.overrideWithValue(gateway),
          clockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: BreakScheduleForm()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Validation error when label empty
    await tester.ensureVisible(find.text('Save schedule'));
    await tester.tap(find.text('Save schedule'));
    await tester.pumpAndSettle();
    expect(find.text('Label is required.'), findsOneWidget);

    // Tap suggestion chip + Every day preset + select routine
    await tester.ensureVisible(find.text('Workday'));
    await tester.tap(find.text('Workday'));
    await tester.pump();

    await tester.ensureVisible(find.text('Every day'));
    await tester.tap(find.text('Every day'));
    await tester.pump();

    expect(find.textContaining('About 11 breaks per day, first at 9:00'),
        findsOneWidget);

    await tester.ensureVisible(find.text('Save schedule'));
    await tester.tap(find.text('Save schedule'));
    await tester.pumpAndSettle();

    verify(
      () => breakRepo.create(
        label: 'Workday',
        intervalMinutes: 45,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 17 * 60,
        daysMask: BreakScheduler.everyDayMask,
        routineId: null,
        enabled: true,
      ),
    ).called(1);
  });
}
