import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/models/insights_models.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/domain/services/insights_summary_service.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';

void main() {
  const service = InsightsSummaryService();
  final now = DateTime.utc(2026, 5, 15, 12, 0);

  group('InsightsPeriod ranges', () {
    test('computes current and previous period boundaries', () {
      final cur7 = InsightsPeriod.days7.currentRange(now);
      final prev7 = InsightsPeriod.days7.previousRange(now);
      expect(cur7.end, now);
      expect(cur7.start, DateTime.utc(2026, 5, 8, 12, 0));
      expect(prev7.end, cur7.start);
      expect(prev7.start, DateTime.utc(2026, 5, 1, 12, 0));

      final cur30 = InsightsPeriod.days30.currentRange(now);
      final prev30 = InsightsPeriod.days30.previousRange(now);
      expect(cur30.start, now.subtract(const Duration(days: 30)));
      expect(prev30.end, cur30.start);
      expect(prev30.start, cur30.start.subtract(const Duration(days: 30)));
    });
  });

  group('AreaInsight & minimum-data / trend thresholds', () {
    test('fills missing days with null and enforces 3-entry minimum rule', () {
      final prevEntries = [
        PainRecord(
          id: 'p1',
          bodyArea: 'neck',
          painLevel: 7,
          loggedAt: now.subtract(const Duration(days: 10)),
        ),
      ];
      final twoCurrent = [
        PainRecord(
          id: 'c1',
          bodyArea: 'neck',
          painLevel: 4,
          loggedAt: now.subtract(const Duration(days: 2)),
        ),
        PainRecord(
          id: 'c2',
          bodyArea: 'neck',
          painLevel: 4,
          loggedAt: now.subtract(const Duration(days: 1)),
        ),
      ];

      final withTwo = service.buildAreaInsight(
        [...prevEntries, ...twoCurrent],
        area: 'neck',
        period: InsightsPeriod.days7,
        now: now,
      );
      expect(withTwo.entryCount, 2);
      expect(withTwo.hasEnoughDataForTrend, isFalse);
      expect(withTwo.trend, isNull);
      expect(withTwo.dailySeries.length, 7);
      expect(
        withTwo.dailySeries.where((d) => d.averageLevel == null).length,
        5,
      );

      final withThree = service.buildAreaInsight(
        [
          ...prevEntries,
          ...twoCurrent,
          PainRecord(
            id: 'c3',
            bodyArea: 'neck',
            painLevel: 4,
            loggedAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
        area: 'neck',
        period: InsightsPeriod.days7,
        now: now,
      );
      expect(withThree.entryCount, 3);
      expect(withThree.hasEnoughDataForTrend, isTrue);
      expect(withThree.trend, TrendLabel.improving);
      expect(withThree.highestLevel, 4);
      expect(withThree.lowestLevel, 4);
    });

    test('classifies exact -1.0 and +1.0 trend thresholds', () {
      List<PainRecord> makeEntries(int prevLevel, int currLevel) => [
            PainRecord(
              id: 'p1',
              bodyArea: 'neck',
              painLevel: prevLevel,
              loggedAt: now.subtract(const Duration(days: 9)),
            ),
            for (var i = 0; i < 3; i++)
              PainRecord(
                id: 'c$i',
                bodyArea: 'neck',
                painLevel: currLevel,
                loggedAt: now.subtract(Duration(days: i + 1)),
              ),
          ];

      final exactImprove = service.buildAreaInsight(
        makeEntries(6, 5),
        area: 'neck',
        period: InsightsPeriod.days7,
        now: now,
      );
      expect(exactImprove.change, -1.0);
      expect(exactImprove.trend, TrendLabel.improving);

      final exactWorse = service.buildAreaInsight(
        makeEntries(5, 6),
        area: 'neck',
        period: InsightsPeriod.days7,
        now: now,
      );
      expect(exactWorse.change, 1.0);
      expect(exactWorse.trend, TrendLabel.worse);
    });
  });

  group('SessionInsight & BreakInsight & Highlights', () {
    test(
        'excludes partial sessions from improvement, counts month boundary, and computes weekly breaks',
        () {
      final sessions = [
        // Previous month (should not count in sessionsThisMonth)
        SessionRecord(
          id: 's_prev',
          routineId: 'r_neck',
          bodyArea: 'neck',
          startedAt: DateTime.utc(2026, 4, 30, 23, 40),
          completedAt: DateTime.utc(2026, 4, 30, 23, 50),
          painBefore: 7,
          painAfter: 5,
          exercisesCompleted: 4,
          exercisesTotal: 4,
        ),
        // This month completed (10 min, drop 4)
        SessionRecord(
          id: 's_best',
          routineId: 'r_back',
          bodyArea: 'lowerBack',
          startedAt: DateTime.utc(2026, 5, 10, 9, 0),
          completedAt: DateTime.utc(2026, 5, 10, 9, 10),
          painBefore: 8,
          painAfter: 4,
          exercisesCompleted: 5,
          exercisesTotal: 5,
        ),
        // Partial session (excluded from improvement, counted in partialSessionsCount)
        SessionRecord(
          id: 's_partial',
          routineId: 'r_back',
          bodyArea: 'lowerBack',
          startedAt: DateTime.utc(2026, 5, 12, 9, 0),
          completedAt: DateTime.utc(2026, 5, 12, 9, 3),
          painBefore: 9,
          painAfter: 1,
          exercisesCompleted: 2,
          exercisesTotal: 5,
        ),
      ];

      final sessionInsight = service.buildSessionInsight(
        sessions,
        routineNamesById: {
          'r_neck': 'Neck release',
          'r_back': 'Lower back unwind',
        },
        now: now,
      );

      expect(sessionInsight.sessionsThisMonth, 1);
      expect(sessionInsight.totalActiveMinutes, 10);
      expect(sessionInsight.partialSessionsCount, 1);
      expect(sessionInsight.bestImprovement?.improvement, 4);
      expect(sessionInsight.lastSession?.sessionId, 's_best');
      expect(sessionInsight.averageImprovementPerRoutine.first.routineName,
          'Lower back unwind');
      expect(
        sessionInsight.averageImprovementPerRoutine.first.averageImprovement,
        4.0,
      );

      final breaks = [
        const BreakScheduleSpec(
          id: 'b1',
          label: 'Workday',
          enabled: true,
          intervalMinutes: 60,
          startMinuteOfDay: 9 * 60,
          endMinuteOfDay: 10 * 60,
          daysMask: BreakScheduler.weekdaysMask, // 5 days * 2 = 10
        ),
      ];
      final breakInsight = service.buildBreakInsight(breaks, now: now);
      expect(breakInsight.scheduledRemindersPerWeek, 10);

      final summary = service.buildSummary(
        painEntries: [
          PainRecord(
            id: 'p1',
            bodyArea: 'neck',
            painLevel: 7,
            loggedAt: now.subtract(const Duration(days: 9)),
          ),
          for (var i = 0; i < 3; i++)
            PainRecord(
              id: 'c$i',
              bodyArea: 'neck',
              painLevel: 5,
              loggedAt: now.subtract(Duration(days: i + 1)),
            ),
        ],
        sessions: sessions,
        breakSchedules: breaks,
        routineNamesById: {
          'r_neck': 'Neck release',
          'r_back': 'Lower back unwind',
        },
        period: InsightsPeriod.days7,
        selectedArea: 'neck',
        now: now,
      );

      expect(summary.highlights.length, lessThanOrEqualTo(3));
      expect(summary.highlights.first, contains('Your logged neck pain'));
      expect(
        summary.highlights.any((h) => h.contains('may be helpful')),
        isTrue,
      );
    });
  });
}
