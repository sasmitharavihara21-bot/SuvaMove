import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/state_widgets.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

class _MockSyncService extends Mock implements SyncService {}

void main() {
  final now = DateTime.utc(2026, 5, 15, 12, 0);

  late _MockSyncService mockSync;

  final samplePain = [
    PainEntry(
      id: 'p_prev',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'neck',
      side: 'both',
      painLevel: 7,
      painType: 'stiff',
      note: null,
      loggedAt: now.subtract(const Duration(days: 9)),
    ),
    for (var i = 0; i < 3; i++)
      PainEntry(
        id: 'p_cur_$i',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'stiff',
        note: null,
        loggedAt: now.subtract(Duration(days: i + 1)),
      ),
    PainEntry(
      id: 'p_back',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'lowerBack',
      side: 'both',
      painLevel: 5,
      painType: 'ache',
      note: null,
      loggedAt: now.subtract(const Duration(days: 1)),
    ),
  ];

  final sampleSessions = [
    SessionLog(
      id: 's1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      routineId: 'r_neck',
      bodyArea: 'neck',
      startedAt: now.subtract(const Duration(minutes: 10)),
      completedAt: now.subtract(const Duration(minutes: 2)),
      painBefore: 6,
      painAfter: 3,
      exercisesCompleted: 4,
      exercisesTotal: 4,
      skippedJson: null,
    ),
  ];

  final sampleRoutines = [
    Routine(
      id: 'r_neck',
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
      description: 'Desk stretch',
    ),
  ];

  final sampleBreaks = [
    BreakSchedule(
      id: 'b1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      label: 'Workday',
      intervalMinutes: 60,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 10 * 60,
      daysMask: BreakScheduler.weekdaysMask,
      routineId: 'r_neck',
      enabled: true,
    ),
  ];

  setUp(() {
    mockSync = _MockSyncService();
    when(() => mockSync.syncNow()).thenAnswer(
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

  testWidgets(
    'InsightsScreen shows loading, error with retry, and empty state',
    (tester) async {
      final painCtrl = StreamController<List<PainEntry>>();
      addTearDown(painCtrl.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            syncServiceProvider.overrideWithValue(mockSync),
            syncStatusProvider.overrideWith(
              (_) => Stream.value(const SyncStatus.synced(null)),
            ),
            insightsPainEntriesProvider.overrideWith((_) => painCtrl.stream),
            sessionsProvider.overrideWith((_) => Stream.value(const [])),
            breaksProvider.overrideWith((_) => Stream.value(const [])),
            routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const InsightsScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(SkeletonLoader), findsWidgets);

      // Full empty state
      painCtrl.add(const []);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Log your first pain check-in'), findsOneWidget);

      // Error state
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('insights-err'),
          overrides: [
            clockProvider.overrideWithValue(() => now),
            syncServiceProvider.overrideWithValue(mockSync),
            syncStatusProvider.overrideWith(
              (_) => Stream.value(const SyncStatus.synced(null)),
            ),
            insightsPainEntriesProvider.overrideWith(
              (_) => Stream<List<PainEntry>>.error(const UnknownFailure()),
            ),
            sessionsProvider.overrideWith((_) => Stream.value(const [])),
            breaksProvider.overrideWith((_) => Stream.value(const [])),
            routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          ],
          child: MaterialApp(
            theme: SuvaTheme.light(),
            home: const InsightsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ErrorView), findsOneWidget);
    },
  );

  testWidgets(
    'InsightsScreen renders charts, table toggle, chip/period switch, routine navigation, pull-to-refresh, and fits 360x640 2.0x text scale',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      String? navigatedTo;
      final router = GoRouter(
        initialLocation: '/insights',
        routes: [
          GoRoute(path: '/insights', builder: (_, _) => const InsightsScreen()),
          GoRoute(
            path: '/routine/:id',
            builder: (_, state) {
              navigatedTo = state.uri.toString();
              return const Scaffold(body: Text('Routine Detail'));
            },
          ),
          GoRoute(
            path: '/breaks',
            builder: (_, _) => const Scaffold(body: Text('Breaks')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            syncServiceProvider.overrideWithValue(mockSync),
            syncStatusProvider.overrideWith(
              (_) => Stream.value(const SyncStatus.synced(null)),
            ),
            insightsPainEntriesProvider.overrideWith(
              (_) => Stream.value(samplePain),
            ),
            sessionsProvider.overrideWith((_) => Stream.value(sampleSessions)),
            breaksProvider.overrideWith((_) => Stream.value(sampleBreaks)),
            routineLibraryProvider.overrideWith(
              (_) => Stream.value(sampleRoutines),
            ),
          ],
          child: MaterialApp.router(
            theme: SuvaTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Charts render and semantics exist
      expect(find.byType(LineChart), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              (w.properties.label?.contains('Daily averages:') ?? false),
        ),
        findsOneWidget,
      );

      // Switch area chip and period
      await tester.ensureVisible(find.text('Neck'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Neck'));
      await tester.pumpAndSettle();
      expect(find.text('7.0 → 4.0'), findsOneWidget);

      await tester.ensureVisible(find.text('30 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('30 days'));
      await tester.pumpAndSettle();

      // Toggle "View as table" then back to chart
      final scrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('View as table'),
        150,
        scrollable: scrollable,
        continuous: true,
      );
      await tester.ensureVisible(find.text('View as table'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('View as table'));
      await tester.pumpAndSettle();
      expect(find.text('View as chart'), findsOneWidget);

      await tester.tap(find.text('View as chart'));
      await tester.pumpAndSettle();

      // Scroll to BarChart & Last session card
      await tester.scrollUntilVisible(
        find.byType(BarChart),
        150,
        scrollable: scrollable,
        continuous: true,
      );
      expect(find.byType(BarChart), findsOneWidget);

      // Pull-to-refresh triggers syncNow via SyncChip tap
      await tester.tap(find.text('Synced'));
      await tester.pump();
      verify(() => mockSync.syncNow()).called(1);

      // Scroll to Last session card and tap -> /routine/r_neck
      await tester.scrollUntilVisible(
        find.text('Before 6 → After 3'),
        -150,
        scrollable: scrollable,
        continuous: true,
      );
      await tester.ensureVisible(find.text('Before 6 → After 3'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Before 6 → After 3'));
      await tester.pumpAndSettle();
      expect(navigatedTo, '/routine/r_neck');
    },
  );

  testWidgets('InsightsScreen handles partial state (pain only, no sessions)', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          syncServiceProvider.overrideWithValue(mockSync),
          syncStatusProvider.overrideWith(
            (_) => Stream.value(const SyncStatus.synced(null)),
          ),
          insightsPainEntriesProvider.overrideWith(
            (_) => Stream.value(samplePain),
          ),
          sessionsProvider.overrideWith((_) => Stream.value(const [])),
          breaksProvider.overrideWith((_) => Stream.value(const [])),
          routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const InsightsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LineChart), findsOneWidget);
    final partialMessage = find.text(
      'Complete a guided mobility session to see how your logged pain responds.',
    );
    await tester.scrollUntilVisible(
      partialMessage,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(partialMessage, findsOneWidget);
  });
}
