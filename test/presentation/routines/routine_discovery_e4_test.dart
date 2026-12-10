import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/services/routine_discovery_service.dart';
import 'package:suvamove/presentation/routines/routine_detail_screen.dart';
import 'package:suvamove/presentation/routines/routines_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:suvamove/providers/session_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _NoOpTicker implements SessionTicker {
  @override
  void start(void Function(Duration elapsed) onTick) {}
  @override
  void stop() {}
  @override
  void dispose() {}
}

class _FakeWakelock implements WakelockService {
  @override
  Future<void> enable() async {}
  @override
  Future<void> disable() async {}
}

class _FakeHaptics implements HapticsService {
  @override
  Future<void> exerciseChanged() async {}
  @override
  Future<void> sessionCompleted() async {}
}

void main() {
  final now = DateTime(2026, 6, 10, 14, 0);

  RoutineSummary makeSummary({
    required String id,
    required String name,
    required String area,
    required int seconds,
    String level = 'gentle',
  }) {
    return RoutineSummary(
      routine: Routine(
        id: id,
        userId: 'preset',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: name,
        targetArea: area,
        level: level,
        isPreset: true,
        description: '$name description',
      ),
      exerciseCount: 3,
      totalDurationSeconds: seconds,
      firstIllustrationKey: 'neck_chin_tuck',
    );
  }

  SessionLog makeSession({
    required String id,
    required String? routineId,
    required DateTime startedAt,
    DateTime? completedAt,
  }) {
    return SessionLog(
      id: id,
      userId: 'u1',
      createdAt: startedAt,
      updatedAt: completedAt ?? startedAt,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      routineId: routineId,
      bodyArea: 'neck',
      startedAt: startedAt,
      completedAt: completedAt,
      painBefore: 5,
      painAfter: 3,
      exercisesCompleted: 3,
      exercisesTotal: 3,
      skippedJson: null,
    );
  }

  group('RoutineDiscoveryService', () {
    const service = RoutineDiscoveryService();

    test('matchesQuickTime respects inclusive boundaries', () {
      expect(
        service.matchesQuickTime(180, RoutineQuickTimeFilter.threeMin),
        isTrue,
      );
      expect(
        service.matchesQuickTime(181, RoutineQuickTimeFilter.threeMin),
        isFalse,
      );
      expect(
        service.matchesQuickTime(300, RoutineQuickTimeFilter.fiveMin),
        isTrue,
      );
      expect(
        service.matchesQuickTime(301, RoutineQuickTimeFilter.fiveMin),
        isFalse,
      );
      expect(
        service.matchesQuickTime(600, RoutineQuickTimeFilter.tenMin),
        isTrue,
      );
      expect(
        service.matchesQuickTime(601, RoutineQuickTimeFilter.tenMin),
        isFalse,
      );
      expect(service.matchesQuickTime(900, null), isTrue);
    });

    test('recentRoutineIds returns up to 5 distinct IDs newest first', () {
      final sessions = [
        makeSession(
          id: 's0',
          routineId: null,
          startedAt: now.subtract(const Duration(minutes: 5)),
          completedAt: now.subtract(const Duration(minutes: 2)),
        ),
        makeSession(
          id: 's1',
          routineId: 'r1',
          startedAt: now.subtract(const Duration(hours: 1)),
          completedAt: now.subtract(const Duration(minutes: 55)),
        ),
        makeSession(
          id: 's2',
          routineId: 'r2',
          startedAt: now.subtract(const Duration(hours: 2)),
          completedAt: now.subtract(const Duration(hours: 2)),
        ),
        makeSession(
          id: 's3',
          routineId: 'r1',
          startedAt: now.subtract(const Duration(hours: 3)),
          completedAt: now.subtract(const Duration(hours: 3)),
        ),
        makeSession(
          id: 's4',
          routineId: 'r3',
          startedAt: now.subtract(const Duration(hours: 4)),
          completedAt: now.subtract(const Duration(hours: 4)),
        ),
        makeSession(
          id: 's5',
          routineId: 'r4',
          startedAt: now.subtract(const Duration(hours: 5)),
          completedAt: now.subtract(const Duration(hours: 5)),
        ),
        makeSession(
          id: 's6',
          routineId: 'r5',
          startedAt: now.subtract(const Duration(hours: 6)),
          completedAt: now.subtract(const Duration(hours: 6)),
        ),
        makeSession(
          id: 's7',
          routineId: 'r6',
          startedAt: now.subtract(const Duration(hours: 7)),
          completedAt: now.subtract(const Duration(hours: 7)),
        ),
      ];

      final ids = service.recentRoutineIds(
        sessions
            .map(
              (s) => SessionHistoryItem(
                routineId: s.routineId,
                startedAt: s.startedAt,
                completedAt: s.completedAt,
              ),
            )
            .toList(),
      );
      expect(ids, ['r1', 'r2', 'r3', 'r4', 'r5']);
    });

    test('doneTodayRoutineIds matches only local calendar day', () {
      final items = [
        SessionHistoryItem(
          routineId: 'r_today',
          startedAt: now.subtract(const Duration(hours: 1)),
          completedAt: now.subtract(const Duration(minutes: 50)),
        ),
        SessionHistoryItem(
          routineId: 'r_yesterday',
          startedAt: now.subtract(const Duration(days: 1)),
          completedAt: now.subtract(const Duration(days: 1)),
        ),
        SessionHistoryItem(
          routineId: 'r_incomplete',
          startedAt: now,
        ),
      ];

      expect(service.doneTodayRoutineIds(items, now: now), {'r_today'});
    });

    test('scaleStepSeconds applies 0.75x and never drops below 5 seconds', () {
      expect(service.scaleStepSeconds(60, 0.75), 45);
      expect(service.scaleStepSeconds(6, 0.75), 5);
      expect(service.scaleStepSeconds(4, 0.75), 5);
      expect(service.scaleStepSeconds(60, 1.0), 60);
    });

    test('sortItems orders by recommended, shortest, mostUsed, and aToZ', () {
      final a = makeSummary(
        id: 'a',
        name: 'Zulu',
        area: 'neck',
        seconds: 180,
      );
      final b = makeSummary(
        id: 'b',
        name: 'Alpha',
        area: 'wrists',
        seconds: 420,
      );
      final c = makeSummary(
        id: 'c',
        name: 'Mid',
        area: 'shoulders',
        seconds: 300,
      );
      final list = [a, b, c];

      expect(
        service
            .sortItems(
              list,
              sort: RoutineSortOrder.recommended,
              idOf: (s) => s.routine.id,
              nameOf: (s) => s.routine.name,
              durationOf: (s) => s.totalDurationSeconds,
              recommendedRoutineId: 'a',
            )
            .map((s) => s.routine.id)
            .toList(),
        ['a', 'b', 'c'],
      );

      expect(
        service
            .sortItems(
              list,
              sort: RoutineSortOrder.shortest,
              idOf: (s) => s.routine.id,
              nameOf: (s) => s.routine.name,
              durationOf: (s) => s.totalDurationSeconds,
            )
            .map((s) => s.routine.id)
            .toList(),
        ['a', 'c', 'b'],
      );

      expect(
        service
            .sortItems(
              list,
              sort: RoutineSortOrder.mostUsed,
              idOf: (s) => s.routine.id,
              nameOf: (s) => s.routine.name,
              durationOf: (s) => s.totalDurationSeconds,
              usageCounts: const {'b': 5, 'c': 2},
            )
            .map((s) => s.routine.id)
            .toList(),
        ['b', 'c', 'a'],
      );

      expect(
        service
            .sortItems(
              list,
              sort: RoutineSortOrder.aToZ,
              idOf: (s) => s.routine.id,
              nameOf: (s) => s.routine.name,
              durationOf: (s) => s.totalDurationSeconds,
            )
            .map((s) => s.routine.id)
            .toList(),
        ['b', 'c', 'a'],
      );
    });
  });

  testWidgets(
      'RoutinesScreen renders For you, Recently used, Done today, quick time + area chips, sort sheet, and fits 360x640 at 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final neck = makeSummary(
      id: 'preset_neck_release',
      name: 'Neck release',
      area: 'neck',
      seconds: 180,
    );
    final wrist = makeSummary(
      id: 'preset_wrist_care',
      name: 'Wrist care',
      area: 'wrists',
      seconds: 420,
    );
    final desk = makeSummary(
      id: 'preset_desk_reset',
      name: 'Desk reset',
      area: 'upperBack',
      seconds: 300,
    );

    final sessions = [
      makeSession(
        id: 's1',
        routineId: 'preset_wrist_care',
        startedAt: now.subtract(const Duration(minutes: 40)),
        completedAt: now.subtract(const Duration(minutes: 30)),
      ),
      makeSession(
        id: 's2',
        routineId: 'preset_desk_reset',
        startedAt: now.subtract(const Duration(days: 2)),
        completedAt: now.subtract(const Duration(days: 2)),
      ),
    ];

    final pain = [
      PainEntry(
        id: 'p1',
        userId: 'u1',
        createdAt: now.subtract(const Duration(hours: 2)),
        updatedAt: now.subtract(const Duration(hours: 2)),
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 6,
        painType: 'tight',
        note: null,
        triggersJson: null,
        loggedAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          routineSummariesProvider.overrideWith(
            (_) => Stream.value([neck, wrist, desk]),
          ),
          favouritesProvider.overrideWith((_, _) => Stream.value(const [])),
          sessionsProvider.overrideWith((_) => Stream.value(sessions)),
          painEntriesProvider.overrideWith((_) => Stream.value(pain)),
          profileProvider.overrideWith((_) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: RoutinesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('For you'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Recently used'),
      150,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Recently used'), findsOneWidget);
    expect(find.text('Done today'), findsWidgets);
    expect(find.byKey(const ValueKey('quick_time_threeMin')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick_time_fiveMin')), findsOneWidget);
    expect(find.byKey(const ValueKey('quick_time_tenMin')), findsOneWidget);

    // Filter by 3 min -> only Neck release (180s) matches.
    await tester.tap(find.byKey(const ValueKey('quick_time_threeMin')));
    await tester.pumpAndSettle();
    expect(find.text('Neck release'), findsWidgets);
    expect(find.text('Wrist care'), findsNothing);

    // Combine with Wrists area chip -> empty state.
    await tester.ensureVisible(find.text('Wrists'));
    await tester.tap(find.text('Wrists'));
    await tester.pumpAndSettle();
    expect(find.text('No matching routines'), findsOneWidget);

    // Clear filters -> open Filters sheet -> select Shortest sort.
    await tester.ensureVisible(find.text('Clear filters'));
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Filters'));
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(find.text('Sort by'), findsOneWidget);
    await tester.ensureVisible(find.text('Shortest'));
    await tester.tap(find.text('Shortest'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Apply filters'));
    await tester.tap(find.text('Apply filters'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'RoutineDetailScreen shows Best for tags, preview carousel, Easier/Standard toggle, and passes ?scale=0.75 at 360x640 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final detail = RoutineDetail(
      routine: Routine(
        id: 'preset_neck',
        userId: 'preset',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: 'Neck release',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: true,
        description: 'Gentle desk relief',
      ),
      items: [
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i1',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'preset_neck',
            exerciseId: 'ex_1',
            position: 0,
            durationSeconds: 60,
          ),
          exercise: const ExercisesTableData(
            id: 'ex_1',
            name: 'Chin tuck',
            bodyArea: 'neck',
            difficulty: 'gentle',
            durationSeconds: 60,
            instructions: 'Draw chin back gently.',
            safetyNote: 'Stop if sharp.',
            illustrationKey: 'neck_chin_tuck',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i2',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'preset_neck',
            exerciseId: 'ex_2',
            position: 1,
            durationSeconds: 4,
          ),
          exercise: const ExercisesTableData(
            id: 'ex_2',
            name: 'Quick nod',
            bodyArea: 'neck',
            difficulty: 'gentle',
            durationSeconds: 4,
            instructions: 'Slow small nod.',
            safetyNote: 'Stay comfortable.',
            illustrationKey: 'neck_chin_tuck',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
      ],
    );

    String? launchedSession;
    final router = GoRouter(
      initialLocation: '/routine/preset_neck',
      routes: [
        GoRoute(
          path: '/routine/:id',
          builder: (_, state) => RoutineDetailScreen(
            routineId: state.pathParameters['id']!,
          ),
        ),
        GoRoute(
          path: '/session/:id',
          builder: (_, state) {
            launchedSession = state.uri.toString();
            return const Scaffold(body: Text('Session'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineDetailProvider('preset_neck').overrideWith(
            (_) => Stream.value(detail),
          ),
          favouritesProvider.overrideWith((_, _) => Stream.value(const [])),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Best for'), findsOneWidget);
    expect(find.text('Desk stiffness'), findsOneWidget);
    expect(find.text('Exercise preview'), findsOneWidget);
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('Easier'), findsOneWidget);
    expect(find.text('Step 1 · 60s'), findsOneWidget);

    // Switch to Easier (0.75x): 60s -> 45s, 4s -> clamped to 5s.
    await tester.ensureVisible(find.text('Easier'));
    await tester.tap(find.text('Easier'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 · 45s'), findsOneWidget);
    expect(find.text('Step 2 · 5s'), findsOneWidget);

    await tester.tap(find.text('Start session'));
    await tester.pumpAndSettle();
    expect(launchedSession, '/session/preset_neck?scale=0.75');
    expect(tester.takeException(), isNull);
  });

  test('SessionController parses ?scale=0.75 and scales steps with 5s floor',
      () async {
    final mockRepo = _MockRoutineRepository();
    final detail = RoutineDetail(
      routine: Routine(
        id: 'preset_neck',
        userId: 'preset',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: 'Neck release',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: true,
        description: null,
      ),
      items: [
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i1',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'preset_neck',
            exerciseId: 'ex_1',
            position: 0,
            durationSeconds: 60,
          ),
          exercise: const ExercisesTableData(
            id: 'ex_1',
            name: 'Chin tuck',
            bodyArea: 'neck',
            difficulty: 'gentle',
            durationSeconds: 60,
            instructions: 'Draw chin back.',
            safetyNote: 'Stop if sharp.',
            illustrationKey: 'neck_chin_tuck',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i2',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'preset_neck',
            exerciseId: 'ex_2',
            position: 1,
            durationSeconds: 4,
          ),
          exercise: const ExercisesTableData(
            id: 'ex_2',
            name: 'Quick nod',
            bodyArea: 'neck',
            difficulty: 'gentle',
            durationSeconds: 4,
            instructions: 'Small nod.',
            safetyNote: 'Stop if sharp.',
            illustrationKey: 'neck_chin_tuck',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
      ],
    );
    when(() => mockRepo.watchById('preset_neck'))
        .thenAnswer((_) => Stream.value(detail));

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRepo),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        sessionTickerFactoryProvider.overrideWithValue(() => _NoOpTicker()),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
      ],
    );
    addTearDown(container.dispose);

    final state = await container.read(
      sessionControllerProvider('preset_neck?scale=0.75').future,
    );
    expect(state.machine.plan.steps[0].durationSeconds, 45);
    expect(state.machine.plan.steps[1].durationSeconds, 5);
  });
}
