import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/domain/models/domain_records.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/domain/services/pain_trend_service.dart';
import 'package:suvamove/domain/services/recommendation_service.dart';
import 'package:suvamove/domain/services/routine_duration_calculator.dart';
import 'package:suvamove/domain/services/safety_service.dart';
import 'package:suvamove/domain/services/session_impact_service.dart';

void main() {
  final now = DateTime.utc(2026, 4, 15, 14, 0); // Wednesday

  group('BodyMapZone', () {
    test('maps finer body-map zones to primary library BodyArea', () {
      expect(BodyMapZone.chest.libraryArea, BodyArea.shoulders);
      expect(BodyMapZone.hips.libraryArea, BodyArea.lowerBack);
      expect(BodyMapZone.knees.libraryArea, BodyArea.legs);
      expect(BodyMapZone.ankles.libraryArea, BodyArea.legs);
    });
  });

  group('PainTrendService', () {
    const service = PainTrendService();

    test('classifies improving, worse, and steady using +-1.0 threshold and builds daily series',
        () {
      final entries = [
        // Previous 7 days (days 8-14 ago): avg = 6.0
        PainRecord(
          id: 'p1',
          bodyArea: 'neck',
          painLevel: 6,
          loggedAt: now.subtract(const Duration(days: 10)),
        ),
        // Current 7 days: avg = 4.0 -> change = -2.0 (improving)
        PainRecord(
          id: 'c1',
          bodyArea: 'neck',
          painLevel: 5,
          loggedAt: now.subtract(const Duration(days: 2)),
        ),
        PainRecord(
          id: 'c2',
          bodyArea: 'neck',
          painLevel: 3,
          loggedAt: now.subtract(const Duration(days: 2, hours: 2)),
        ),
      ];

      final improving = service.analyze(
        entries,
        bodyArea: 'neck',
        periodDays: 7,
        now: now,
      );
      expect(improving.currentAverage, 4.0);
      expect(improving.previousAverage, 6.0);
      expect(improving.change, -2.0);
      expect(improving.trend, TrendLabel.improving);
      expect(improving.dailySeries, hasLength(1));
      expect(improving.dailySeries.single.count, 2);

      // Worse case: previous = 3.0, current = 4.0 -> change = +1.0
      final worse = service.analyze(
        [
          PainRecord(
            id: 'p1',
            bodyArea: 'neck',
            painLevel: 3,
            loggedAt: now.subtract(const Duration(days: 9)),
          ),
          PainRecord(
            id: 'c1',
            bodyArea: 'neck',
            painLevel: 4,
            loggedAt: now.subtract(const Duration(days: 1)),
          ),
        ],
        bodyArea: 'neck',
        periodDays: 7,
        now: now,
      );
      expect(worse.trend, TrendLabel.worse);

      // Steady case: change = -0.5
      final steady = service.analyze(
        [
          PainRecord(
            id: 'p1',
            bodyArea: 'neck',
            painLevel: 4,
            loggedAt: now.subtract(const Duration(days: 9)),
          ),
          PainRecord(
            id: 'c1',
            bodyArea: 'neck',
            painLevel: 3,
            loggedAt: now.subtract(const Duration(days: 1)),
          ),
          PainRecord(
            id: 'c2',
            bodyArea: 'neck',
            painLevel: 4,
            loggedAt: now.subtract(const Duration(days: 2)),
          ),
        ],
        bodyArea: 'neck',
        periodDays: 7,
        now: now,
      );
      expect(steady.trend, TrendLabel.steady);
    });
  });

  group('SessionImpactService', () {
    const service = SessionImpactService();

    test('computes average improvement, best improvement, monthly count, and minutes',
        () {
      final stats = service.analyze(
        [
          SessionRecord(
            id: 's1',
            routineId: 'r1',
            bodyArea: 'neck',
            startedAt: DateTime.utc(2026, 4, 10, 9, 0),
            completedAt: DateTime.utc(2026, 4, 10, 9, 5),
            painBefore: 7,
            painAfter: 3,
            exercisesCompleted: 5,
            exercisesTotal: 5,
          ),
          SessionRecord(
            id: 's2',
            routineId: 'r1',
            bodyArea: 'neck',
            startedAt: DateTime.utc(2026, 4, 12, 9, 0),
            completedAt: DateTime.utc(2026, 4, 12, 9, 3),
            painBefore: 5,
            painAfter: 3,
            exercisesCompleted: 3,
            exercisesTotal: 3,
          ),
          // Previous month session
          SessionRecord(
            id: 's3',
            routineId: null,
            bodyArea: 'legs',
            startedAt: DateTime.utc(2026, 3, 20, 9, 0),
            completedAt: DateTime.utc(2026, 3, 20, 9, 2),
            painBefore: 4,
            painAfter: 3,
            exercisesCompleted: 2,
            exercisesTotal: 2,
          ),
        ],
        now: now,
      );

      expect(stats.averageImprovementByRoutine['r1'], 3.0);
      expect(stats.averageImprovementByRoutine['quick_reset'], 1.0);
      expect(stats.bestSingleImprovement, 4);
      expect(stats.sessionsThisMonth, 2);
      expect(stats.totalCompletedMinutes, 10);
    });
  });

  group('RecommendationService', () {
    const service = RecommendationService();

    test('prioritizes 48h highest pain, then workType, then time of day', () {
      final byPain = service.suggest(
        recentPain: [
          PainRecord(
            id: '1',
            bodyArea: 'wrists',
            painLevel: 7,
            loggedAt: now.subtract(const Duration(hours: 20)),
          ),
          PainRecord(
            id: '2',
            bodyArea: 'neck',
            painLevel: 9,
            loggedAt: now.subtract(const Duration(hours: 60)), // > 48h
          ),
        ],
        workType: 'desk',
        now: now,
      );
      expect(byPain.routineId, 'preset_wrist_care');
      expect(byPain.reason, contains('7/10'));

      final byWork = service.suggest(
        recentPain: const [],
        workType: 'driver',
        now: now,
      );
      expect(byWork.routineId, 'preset_drivers_stretch');

      final morning = service.suggest(
        recentPain: const [],
        workType: null,
        now: DateTime.utc(2026, 4, 15, 8, 30),
      );
      expect(morning.routineId, 'preset_neck_release');

      final evening = service.suggest(
        recentPain: const [],
        workType: null,
        now: DateTime.utc(2026, 4, 15, 20, 0),
      );
      expect(evening.routineId, 'preset_lower_back_relief');
    });
  });

  group('SafetyService', () {
    const service = SafetyService();

    test('flags >= 8 immediately and >= 7 three times in 7 days, respecting boundaries',
        () {
      // 2 entries of 7 -> null
      expect(
        service.evaluate(
          [
            PainRecord(
              id: '1',
              bodyArea: 'neck',
              painLevel: 7,
              loggedAt: now.subtract(const Duration(days: 1)),
            ),
            PainRecord(
              id: '2',
              bodyArea: 'neck',
              painLevel: 7,
              loggedAt: now.subtract(const Duration(days: 2)),
            ),
            // Outside 7-day window
            PainRecord(
              id: 'old',
              bodyArea: 'neck',
              painLevel: 7,
              loggedAt: now.subtract(const Duration(days: 8)),
            ),
          ],
          now: now,
        ),
        isNull,
      );

      // 3 entries of 7 within 7 days -> advisory
      final repeated = service.evaluate(
        [
          PainRecord(
            id: '1',
            bodyArea: 'neck',
            painLevel: 7,
            loggedAt: now.subtract(const Duration(days: 1)),
          ),
          PainRecord(
            id: '2',
            bodyArea: 'neck',
            painLevel: 7,
            loggedAt: now.subtract(const Duration(days: 3)),
          ),
          PainRecord(
            id: '3',
            bodyArea: 'neck',
            painLevel: 7,
            loggedAt: now.subtract(const Duration(days: 7)),
          ),
        ],
        now: now,
      );
      expect(repeated, isNotNull);
      expect(repeated!.isSevere, isFalse);

      // Single entry of 8 -> severe advisory
      final severe = service.evaluate(
        [
          PainRecord(
            id: 's1',
            bodyArea: 'lowerBack',
            painLevel: 8,
            loggedAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
        now: now,
      );
      expect(severe, isNotNull);
      expect(severe!.isSevere, isTrue);
    });
  });

  group('RoutineDurationCalculator', () {
    const calc = RoutineDurationCalculator();

    test('sums and formats seconds', () {
      final total = calc.totalSeconds([60, 90, 60]);
      expect(total, 210);
      expect(calc.formatDuration(total), '3 min 30 s');
      expect(calc.formatDuration(45), '45 s');
      expect(calc.formatDuration(180), '3 min');
    });
  });

  group('BreakScheduler', () {
    const scheduler = BreakScheduler();

    test('computes next slot across weekdays and handles invalid/disabled inputs',
        () {
      // Disabled -> null
      expect(
        scheduler.nextBreakTime(
          enabled: false,
          intervalMinutes: 60,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 31,
          now: DateTime(2026, 4, 15, 10, 0),
        ),
        isNull,
      );

      // Empty mask -> null
      expect(
        scheduler.nextBreakTime(
          enabled: true,
          intervalMinutes: 60,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 0,
          now: DateTime(2026, 4, 15, 10, 0),
        ),
        isNull,
      );

      // Crossing midnight -> null
      expect(
        scheduler.nextBreakTime(
          enabled: true,
          intervalMinutes: 60,
          startMinuteOfDay: 1200,
          endMinuteOfDay: 300,
          daysMask: 31,
          now: DateTime(2026, 4, 15, 10, 0),
        ),
        isNull,
      );

      // Wednesday 10:15 with 60-min interval from 09:00..17:00 -> 11:00
      expect(
        scheduler.nextBreakTime(
          enabled: true,
          intervalMinutes: 60,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 31, // Mon-Fri
          now: DateTime(2026, 4, 15, 10, 15),
        ),
        DateTime(2026, 4, 15, 11, 0),
      );

      // Friday 17:30 (past endMinuteOfDay) with Mon-Fri mask -> Monday 09:00
      expect(
        scheduler.nextBreakTime(
          enabled: true,
          intervalMinutes: 60,
          startMinuteOfDay: 540,
          endMinuteOfDay: 1020,
          daysMask: 31,
          now: DateTime(2026, 4, 17, 17, 30),
        ),
        DateTime(2026, 4, 20, 9, 0),
      );
    });
  });
}
