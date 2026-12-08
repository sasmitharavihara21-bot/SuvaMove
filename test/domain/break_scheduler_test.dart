import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';

void main() {
  const scheduler = BreakScheduler();
  const planner = BreakNotificationPlanner();

  group('BreakScheduler.occurrencesBetween', () {
    test('respects weekday mask bits, boundaries, and interval alignment', () {
      // 2026-05-04 is Monday.
      const spec = BreakScheduleSpec(
        id: 's1',
        label: 'Workday',
        enabled: true,
        intervalMinutes: 60,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 11 * 60,
        daysMask: 1 << 0, // Monday only
      );

      final occurrences = scheduler.occurrencesBetween(
        spec,
        DateTime(2026, 5, 4, 9, 0), // exactly at start
        DateTime(2026, 5, 4, 11, 0), // exactly at end
      );

      expect(occurrences, [
        DateTime(2026, 5, 4, 9, 0),
        DateTime(2026, 5, 4, 10, 0),
        DateTime(2026, 5, 4, 11, 0),
      ]);
    });

    test('excludes disabled schedules and empty weekday masks', () {
      const disabled = BreakScheduleSpec(
        id: 's1',
        label: 'Disabled',
        enabled: false,
        intervalMinutes: 30,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 17 * 60,
        daysMask: BreakScheduler.everyDayMask,
      );
      const emptyMask = BreakScheduleSpec(
        id: 's2',
        label: 'No days',
        enabled: true,
        intervalMinutes: 30,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 17 * 60,
        daysMask: 0,
      );

      final from = DateTime(2026, 5, 4, 8, 0);
      final to = DateTime(2026, 5, 6, 18, 0);
      expect(scheduler.occurrencesBetween(disabled, from, to), isEmpty);
      expect(scheduler.occurrencesBetween(emptyMask, from, to), isEmpty);
    });

    test('handles 48-hour window across midnight and across week boundary', () {
      // 2026-05-10 is Sunday (bit 6 = 64); 2026-05-11 is Monday (bit 0 = 1).
      const spec = BreakScheduleSpec(
        id: 's1',
        label: 'Weekend + Mon',
        enabled: true,
        intervalMinutes: 120,
        startMinuteOfDay: 10 * 60,
        endMinuteOfDay: 12 * 60,
        daysMask: (1 << 6) | (1 << 0),
      );

      final from = DateTime(2026, 5, 10, 11, 0);
      final to = from.add(const Duration(hours: 48));
      final occurrences = scheduler.occurrencesBetween(spec, from, to);

      expect(occurrences, [
        DateTime(2026, 5, 10, 12, 0),
        DateTime(2026, 5, 11, 10, 0),
        DateTime(2026, 5, 11, 12, 0),
      ]);
    });

    test('nextBreakAcross selects soonest break across enabled schedules', () {
      final now = DateTime(2026, 5, 4, 9, 15); // Monday
      const s1 = BreakScheduleSpec(
        id: 's1',
        label: 'Hourly',
        enabled: true,
        intervalMinutes: 60,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 17 * 60,
        daysMask: BreakScheduler.weekdaysMask,
      );
      const s2 = BreakScheduleSpec(
        id: 's2',
        label: 'Quick',
        enabled: true,
        intervalMinutes: 30,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 17 * 60,
        daysMask: BreakScheduler.weekdaysMask,
        routineId: 'preset_neck_release',
      );

      final next = scheduler.nextBreakAcross([s1, s2], now);
      expect(next, isNotNull);
      expect(next!.scheduleId, 's2');
      expect(next.scheduledAt, DateTime(2026, 5, 4, 9, 30));
      expect(next.routineId, 'preset_neck_release');
    });
  });

  group('BreakNotificationPlanner', () {
    test('produces stable IDs, chronological ordering, and cap of 60', () {
      final now = DateTime(2026, 5, 4, 8, 0); // Monday
      const dense = BreakScheduleSpec(
        id: 'dense',
        label: 'Frequent',
        enabled: true,
        intervalMinutes: 15,
        startMinuteOfDay: 8 * 60,
        endMinuteOfDay: 22 * 60,
        daysMask: BreakScheduler.everyDayMask,
      );

      final firstPlan = planner.plan(schedules: [dense], now: now);
      final secondPlan = planner.plan(schedules: [dense], now: now);

      expect(firstPlan.length, BreakNotificationPlanner.maxNotifications);
      expect(
        firstPlan.map((e) => e.id).toList(),
        secondPlan.map((e) => e.id).toList(),
      );

      for (var i = 1; i < firstPlan.length; i++) {
        expect(
          firstPlan[i].scheduledAt.isAfter(firstPlan[i - 1].scheduledAt) ||
              firstPlan[i].scheduledAt.isAtSameMomentAs(
                    firstPlan[i - 1].scheduledAt,
                  ),
          isTrue,
        );
      }
    });

    test('formats body and payload with and without a linked routine', () {
      final now = DateTime(2026, 5, 4, 8, 30);
      const withRoutine = BreakScheduleSpec(
        id: 's_routine',
        label: 'Workday',
        enabled: true,
        intervalMinutes: 60,
        startMinuteOfDay: 9 * 60,
        endMinuteOfDay: 9 * 60 + 30,
        daysMask: 1 << 0,
        routineId: 'r_neck',
      );
      const withoutRoutine = BreakScheduleSpec(
        id: 's_quick',
        label: 'Study',
        enabled: true,
        intervalMinutes: 60,
        startMinuteOfDay: 10 * 60,
        endMinuteOfDay: 10 * 60 + 30,
        daysMask: 1 << 0,
      );

      final plan = planner.plan(
        schedules: [withRoutine, withoutRoutine],
        now: now,
        routineNames: {'r_neck': 'Neck release'},
      );

      expect(plan.length, 2);
      expect(plan[0].body, 'Neck release · 2 min');
      expect(jsonDecode(plan[0].payload)['routineId'], 'r_neck');

      expect(plan[1].body, 'Take a 2-minute stretch break');
      expect(jsonDecode(plan[1].payload)['routineId'], 'quick-reset');
    });
  });
}
