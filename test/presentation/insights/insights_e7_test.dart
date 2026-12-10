import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_pain_calendar.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';
import 'package:suvamove/presentation/insights/insights_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/insights_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

void main() {
  const service = InsightsE7Service();

  CalendarPainInput makePain({
    required String id,
    required DateTime at,
    int level = 5,
    String area = 'neck',
    List<String> triggers = const [],
  }) {
    return CalendarPainInput(
      id: id,
      bodyArea: area,
      painLevel: level,
      painType: 'tight',
      triggers: triggers,
      loggedAt: at,
    );
  }

  CalendarSessionInput makeSessionInput({
    required String id,
    required DateTime at,
    int minutes = 5,
    String area = 'neck',
    bool completed = true,
  }) {
    return CalendarSessionInput(
      id: id,
      title: 'Neck release',
      bodyArea: area,
      startedAt: at,
      completedAt: completed ? at.add(Duration(minutes: minutes)) : null,
    );
  }

  group('InsightsE7Service', () {
    test('buildMonthGrid handles 28, 30, 31 day months and all 7 start weekdays',
        () {
      // 2026 months cover 28 (Feb), 30 (Apr/Jun/Sep/Nov), 31 (Jan/Mar/etc.)
      // and we test a span across 2025-2026 covering all 7 weekdays (1..7).
      final seenWeekdays = <int>{};
      for (var m = 1; m <= 12; m++) {
        for (final y in [2025, 2026]) {
          final first = DateTime(y, m, 1);
          seenWeekdays.add(first.weekday);
          final grid = service.buildMonthGrid(
            year: y,
            month: m,
            entries: const [],
            sessions: const [],
          );
          final expectedDays = DateTime(y, m + 1, 0).day;
          expect(grid.days.length, expectedDays);
          expect(grid.leadingEmptyDays, first.weekday - DateTime.monday);
        }
      }
      expect(seenWeekdays, {1, 2, 3, 4, 5, 6, 7});
      // Explicit 28-day Feb 2026 check.
      expect(
        service
            .buildMonthGrid(
              year: 2026,
              month: 2,
              entries: const [],
              sessions: const [],
            )
            .days
            .length,
        28,
      );
    });

    test('buildMonthGrid computes daily averages and respects area filter', () {
      final entries = [
        makePain(id: '1', at: DateTime(2026, 3, 12, 9), level: 4, area: 'neck'),
        makePain(id: '2', at: DateTime(2026, 3, 12, 18), level: 6, area: 'neck'),
        makePain(
            id: '3', at: DateTime(2026, 3, 12, 20), level: 9, area: 'wrists'),
      ];
      final allGrid = service.buildMonthGrid(
        year: 2026,
        month: 3,
        entries: entries,
        sessions: const [],
      );
      expect(allGrid.days[11].averagePain, closeTo(19 / 3, 0.001));
      expect(allGrid.days[11].entryCount, 3);

      final neckGrid = service.buildMonthGrid(
        year: 2026,
        month: 3,
        entries: entries,
        sessions: const [],
        selectedArea: 'neck',
      );
      expect(neckGrid.days[11].averagePain, 5.0);
      expect(neckGrid.days[11].entryCount, 2);
    });

    test('computeCommonTriggers enforces >= 5 entries and >= 1.5 difference',
        () {
      // 4 entries with tag -> excluded even if difference is huge.
      final fourOnly = [
        for (var i = 0; i < 4; i++)
          makePain(
            id: 'w$i',
            at: DateTime(2026, 3, i + 1),
            level: 8,
            triggers: const ['long_sitting'],
          ),
        for (var i = 0; i < 5; i++)
          makePain(id: 'o$i', at: DateTime(2026, 3, i + 10), level: 2),
      ];
      expect(service.computeCommonTriggers(fourOnly), isEmpty);

      // 5 entries with tag, difference 1.4 -> excluded.
      // withoutTag avg = 4.0; withTag avg = 5.4 -> diff = 1.4.
      final diff14 = [
        for (var i = 0; i < 3; i++)
          makePain(
            id: 'w$i',
            at: DateTime(2026, 3, i + 1),
            level: 5,
            triggers: const ['long_sitting'],
          ),
        for (var i = 3; i < 5; i++)
          makePain(
            id: 'w$i',
            at: DateTime(2026, 3, i + 1),
            level: 6,
            triggers: const ['long_sitting'],
          ),
        for (var i = 0; i < 5; i++)
          makePain(id: 'o$i', at: DateTime(2026, 3, i + 10), level: 4),
      ];
      expect(service.computeCommonTriggers(diff14), isEmpty);

      // 5 entries with tag, difference 1.5 -> included (avg 5.5 vs 4.0).
      final diff15 = [
        makePain(
          id: 'w0',
          at: DateTime(2026, 3, 1),
          level: 5,
          triggers: const ['long_sitting'],
        ),
        makePain(
          id: 'w1',
          at: DateTime(2026, 3, 2),
          level: 5,
          triggers: const ['long_sitting'],
        ),
        makePain(
          id: 'w2',
          at: DateTime(2026, 3, 3),
          level: 6,
          triggers: const ['long_sitting'],
        ),
        makePain(
          id: 'w3',
          at: DateTime(2026, 3, 4),
          level: 6,
          triggers: const ['long_sitting'],
        ),
        makePain(
          id: 'w4',
          at: DateTime(2026, 3, 5),
          level: 5,
          triggers: const ['long_sitting'],
        ), // avg = 27/5 = 5.4 -> bump one to 6 -> 28/5 = 5.6
        for (var i = 0; i < 5; i++)
          makePain(id: 'o$i', at: DateTime(2026, 3, i + 10), level: 4),
      ];
      diff15[4] = makePain(
        id: 'w4',
        at: DateTime(2026, 3, 5),
        level: 6,
        triggers: const ['long_sitting'],
      );
      // With 28/5 = 5.6 vs 4.0 -> 1.6 >= 1.5. Also test exact 1.5 (5.5 vs 4.0):
      final exact15 = [
        for (var i = 0; i < 5; i++)
          makePain(
            id: 'e$i',
            at: DateTime(2026, 3, i + 1),
            level: i < 3 ? 5 : 6,
            triggers: const ['screen_time'],
          ),
        for (var i = 0; i < 5; i++)
          makePain(id: 'n$i', at: DateTime(2026, 3, i + 10), level: 4),
      ];
      exact15.add(
        makePain(
          id: 'e5',
          at: DateTime(2026, 3, 6),
          level: 6,
          triggers: const ['screen_time'],
        ),
      );
      final res = service.computeCommonTriggers(exact15);
      expect(res.length, 1);
      expect(res.first.label, 'Screen time');
      expect(res.first.difference, closeTo(1.5, 0.001));
    });

    test('buildWeeklyRecap hides when insufficient data and computes stats when present',
        () {
      final now = DateTime(2026, 6, 10, 12, 0);
      final insufficient = service.buildWeeklyRecap(
        entries: [makePain(id: 'p1', at: now, level: 4)],
        sessions: const [],
        now: now,
      );
      expect(insufficient.hasEnoughData, isFalse);

      final recap = service.buildWeeklyRecap(
        entries: [
          makePain(id: 'p1', at: now.subtract(const Duration(days: 1)), level: 4),
          makePain(id: 'p2', at: now, level: 4),
          makePain(id: 'p3', at: now.subtract(const Duration(days: 8)), level: 6),
        ],
        sessions: [
          makeSessionInput(id: 's1', at: now, minutes: 6),
          makeSessionInput(
            id: 's2',
            at: now.subtract(const Duration(days: 2)),
            minutes: 4,
          ),
        ],
        now: now,
      );
      expect(recap.hasEnoughData, isTrue);
      expect(recap.sessionsCompleted, 2);
      expect(recap.activeMinutes, 10);
      expect(recap.painChangeVsLastWeek, closeTo(-2.0, 0.001));
    });
  });

  test('CalendarMonthNotifier limits nextMonth to current month', () {
    final now = DateTime(2026, 3, 12);
    final container = ProviderContainer(
      overrides: [clockProvider.overrideWithValue(() => now)],
    );
    addTearDown(container.dispose);

    expect(container.read(calendarMonthProvider), (year: 2026, month: 3));
    container.read(calendarMonthProvider.notifier).nextMonth();
    expect(container.read(calendarMonthProvider), (year: 2026, month: 3));

    container.read(calendarMonthProvider.notifier).previousMonth();
    expect(container.read(calendarMonthProvider), (year: 2026, month: 2));

    container.read(calendarMonthProvider.notifier).nextMonth();
    expect(container.read(calendarMonthProvider), (year: 2026, month: 3));
  });

  testWidgets(
      'SuvaPainCalendar renders cells with Semantics and opens day sheet on tap',
      (tester) async {
    final now = DateTime(2026, 3, 12);
    final grid = service.buildMonthGrid(
      year: 2026,
      month: 3,
      entries: [
        makePain(id: 'e1', at: DateTime(2026, 3, 12, 9), level: 4),
        makePain(id: 'e2', at: DateTime(2026, 3, 12, 17), level: 6),
      ],
      sessions: [
        makeSessionInput(id: 's1', at: DateTime(2026, 3, 12, 10), minutes: 5),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: SuvaTheme.light(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: SuvaPainCalendar(
              grid: grid,
              now: now,
              onPreviousMonth: () {},
              onNextMonth: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('12 March, average pain 5, 2 entries'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('1 March, no entries'), findsOneWidget);

    await tester.tap(
      find.bySemanticsLabel('12 March, average pain 5, 2 entries'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pain entries'), findsOneWidget);
    expect(find.text('Sessions'), findsOneWidget);
    expect(find.text('Neck release'), findsOneWidget);
  });

  testWidgets(
      'InsightsScreen renders WeeklyRecapCard, SuvaPainCalendar, CommonTriggersCard, and View as table at 360x640 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final now = DateTime(2026, 3, 12, 14, 0);
    final painRows = [
      for (var i = 0; i < 5; i++)
        PainEntry(
          id: 'w$i',
          userId: 'u1',
          createdAt: now.subtract(Duration(days: i)),
          updatedAt: now.subtract(Duration(days: i)),
          isDeleted: false,
          syncStatus: 'synced',
          syncAttempts: 0,
          lastError: null,
          bodyArea: 'neck',
          side: 'both',
          painLevel: 7,
          painType: 'tight',
          note: null,
          triggersJson: jsonEncode(['long_sitting']),
          loggedAt: now.subtract(Duration(days: i)),
        ),
      for (var i = 0; i < 5; i++)
        PainEntry(
          id: 'o$i',
          userId: 'u1',
          createdAt: now.subtract(Duration(days: i + 6)),
          updatedAt: now.subtract(Duration(days: i + 6)),
          isDeleted: false,
          syncStatus: 'synced',
          syncAttempts: 0,
          lastError: null,
          bodyArea: 'neck',
          side: 'both',
          painLevel: 4,
          painType: 'tight',
          note: null,
          triggersJson: null,
          loggedAt: now.subtract(Duration(days: i + 6)),
        ),
    ];

    final sessionRows = [
      SessionLog(
        id: 's1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        routineId: null,
        bodyArea: 'neck',
        startedAt: now.subtract(const Duration(minutes: 6)),
        completedAt: now,
        painBefore: 6,
        painAfter: 4,
        exercisesCompleted: 3,
        exercisesTotal: 3,
        skippedJson: null,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          insightsPainEntriesProvider.overrideWith((_) => Stream.value(painRows)),
          sessionsProvider.overrideWith((_) => Stream.value(sessionRows)),
          breaksProvider.overrideWith((_) => Stream.value(const [])),
          routineLibraryProvider.overrideWith((_) => Stream.value(const [])),
          syncStatusProvider
              .overrideWith((_) => Stream.value(const SyncStatus.synced(null))),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const InsightsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final verticalScroll = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('This week'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('This week'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byType(SuvaPainCalendar),
      200,
      scrollable: verticalScroll,
    );
    expect(find.byType(SuvaPainCalendar), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Common triggers'),
      200,
      scrollable: verticalScroll,
    );
    expect(find.text('Common triggers'), findsOneWidget);
    expect(find.textContaining('Long sitting'), findsOneWidget);
    expect(find.textContaining('may be linked'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
