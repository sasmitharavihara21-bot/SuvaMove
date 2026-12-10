import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/notifications/notification_service.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';
import 'package:suvamove/presentation/breaks/breaks_screen.dart';
import 'package:suvamove/presentation/profile/profile_screen.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/daily_checkin_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';

import '../../helpers/fake_notification_gateway.dart';

class _MockBreakRepository extends Mock implements BreakRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  final now = DateTime(2026, 6, 10, 10, 0);

  BreakSchedule makeSchedule({
    String id = 'sched_1',
    String? routineId = 'preset_neck',
  }) {
    return BreakSchedule(
      id: id,
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      label: 'Desk work',
      enabled: true,
      intervalMinutes: 30,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 17 * 60,
      daysMask: 0x7F,
      routineId: routineId,
    );
  }

  Routine makeRoutine({
    String id = 'preset_neck',
    String name = 'Neck release',
  }) {
    return Routine(
      id: id,
      userId: 'preset',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      name: name,
      targetArea: 'neck',
      level: 'gentle',
      isPreset: true,
      description: null,
    );
  }

  test(
      'BreakNotificationPlanner and BreakReminderService keep check-in IDs separate from break IDs and 60-break cap',
      () async {
    final gateway = FakeNotificationGateway();
    final mockBreaks = _MockBreakRepository();
    final mockRoutines = _MockRoutineRepository();

    when(() => mockBreaks.getEnabled())
        .thenAnswer((_) async => [makeSchedule()]);
    when(() => mockRoutines.watchAll())
        .thenAnswer((_) => Stream.value([makeRoutine()]));

    final service = BreakReminderService(
      gateway: gateway,
      breakRepository: mockBreaks,
      routineRepository: mockRoutines,
      areRemindersEnabled: () => true,
      clock: () => now,
    );

    await service.rescheduleDailyCheckIn(enabled: true, hour: 20, minute: 0);
    await service.reschedule();

    expect(
      gateway.scheduled.containsKey(
        BreakNotificationPlanner.dailyCheckInNotificationId,
      ),
      isTrue,
    );
    expect(
      gateway.cancelledIds.contains(
        BreakNotificationPlanner.dailyCheckInNotificationId,
      ),
      isFalse,
    );

    final breakIds = gateway.scheduled.keys
        .where((id) => id != BreakNotificationPlanner.dailyCheckInNotificationId)
        .toList();
    expect(breakIds.length, lessThanOrEqualTo(BreakNotificationPlanner.maxNotifications));
    for (final id in breakIds) {
      expect(
        id < BreakNotificationPlanner.reservedMinId ||
            id > BreakNotificationPlanner.reservedMaxId,
        isTrue,
      );
    }
    expect(gateway.scheduled[breakIds.first]!.includeBreakActions, isTrue);
  });

  test('DailyCheckInNotifier schedules, reschedules on time change, and cancels on toggle off',
      () async {
    SharedPreferences.setMockInitialValues({});
    final gateway = FakeNotificationGateway();
    final mockBreaks = _MockBreakRepository();
    final mockRoutines = _MockRoutineRepository();
    when(() => mockBreaks.getEnabled()).thenAnswer((_) async => const []);
    when(() => mockRoutines.watchAll())
        .thenAnswer((_) => Stream.value(const []));

    final container = ProviderContainer(
      overrides: [
        notificationGatewayProvider.overrideWithValue(gateway),
        breakRepositoryProvider.overrideWithValue(mockBreaks),
        routineRepositoryProvider.overrideWithValue(mockRoutines),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);

    final initial = container.read(dailyCheckInProvider);
    expect(initial.enabled, isFalse);
    expect(initial.hour, 20);
    expect(initial.minute, 0);

    await container.read(dailyCheckInProvider.notifier).setEnabled(true);
    final checkInCall = gateway
        .scheduled[BreakNotificationPlanner.dailyCheckInNotificationId];
    expect(checkInCall, isNotNull);
    expect(checkInCall!.body, 'How does your body feel today?');
    expect(checkInCall.when, DateTime(2026, 6, 10, 20, 0));
    expect(checkInCall.repeatDaily, isTrue);

    await container
        .read(dailyCheckInProvider.notifier)
        .setTime(const TimeOfDay(hour: 9, minute: 30));
    final updatedCall = gateway
        .scheduled[BreakNotificationPlanner.dailyCheckInNotificationId]!;
    expect(updatedCall.when, DateTime(2026, 6, 11, 9, 30));

    await container.read(dailyCheckInProvider.notifier).setEnabled(false);
    expect(
      gateway.scheduled
          .containsKey(BreakNotificationPlanner.dailyCheckInNotificationId),
      isFalse,
    );
    expect(
      gateway.cancelledIds,
      contains(BreakNotificationPlanner.dailyCheckInNotificationId),
    );
  });

  test('Snooze 10 min schedules exactly one extra notification 10 minutes later',
      () async {
    final gateway = FakeNotificationGateway();
    final payload = jsonEncode({'type': 'break', 'routineId': 'preset_neck'});

    await handleBreakNotificationAction(
      actionId: NotificationActionIds.snooze10Min,
      payload: payload,
      gateway: gateway,
      now: now,
    );

    expect(gateway.scheduled.length, 1);
    final snoozed =
        gateway.scheduled[BreakNotificationPlanner.snoozeNotificationId]!;
    expect(snoozed.when, now.add(const Duration(minutes: 10)));
    expect(snoozed.payload, payload);
    expect(snoozed.includeBreakActions, isTrue);
  });

  test('Payload routing handles both Start now break and Daily check-in targets',
      () async {
    final gateway = FakeNotificationGateway();
    final service = NotificationService(gateway: gateway, clock: () => now);
    await service.initialize();

    final received = <NotificationTapTarget>[];
    final sub = service.tapTargets.listen(received.add);
    addTearDown(sub.cancel);
    addTearDown(service.dispose);

    final breakPayload =
        jsonEncode({'type': 'break', 'routineId': 'preset_neck'});
    final checkInPayload = BreakNotificationPlanner.dailyCheckInPayload();

    gateway.simulateTap(breakPayload);
    gateway.simulateTap(checkInPayload);
    await Future<void>.delayed(Duration.zero);

    expect(received.length, 2);
    expect(
      NotificationService.resolveRouteForTarget(
        target: received[0],
        isSignedIn: true,
        hasAcceptedDisclaimer: true,
      ),
      '/session/preset_neck',
    );
    expect(
      NotificationService.resolveRouteForTarget(
        target: received[1],
        isSignedIn: true,
        hasAcceptedDisclaimer: true,
      ),
      '/body',
    );
  });

  testWidgets(
      'BreaksScreen shows linked routine name and Skip today without changing schedule at 360x640 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final gateway = FakeNotificationGateway();
    final schedule = makeSchedule();
    final routine = makeRoutine();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          notificationGatewayProvider.overrideWithValue(gateway),
          breaksProvider.overrideWith((_) => Stream.value([schedule])),
          routineLibraryProvider.overrideWith((_) => Stream.value([routine])),
          profileProvider.overrideWith((_) => Stream.value(null)),
          breakTickerProvider.overrideWith((_) => Stream.value(now)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: BreaksScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Neck release'), findsWidgets);
    expect(find.text('Skip today'), findsOneWidget);

    await tester.ensureVisible(find.text('Skip today'));
    await tester.tap(find.text('Skip today'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Skipped for today'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'ProfileScreen renders Daily check-in switch and Check-in time at 360x640 2.0x',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final gateway = FakeNotificationGateway();
    final mockBreaks = _MockBreakRepository();
    final mockRoutines = _MockRoutineRepository();
    when(() => mockBreaks.getEnabled()).thenAnswer((_) async => const []);
    when(() => mockRoutines.watchAll())
        .thenAnswer((_) => Stream.value(const []));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationGatewayProvider.overrideWithValue(gateway),
          breakRepositoryProvider.overrideWithValue(mockBreaks),
          routineRepositoryProvider.overrideWithValue(mockRoutines),
          currentUserProvider.overrideWithValue(null),
          profileProvider.overrideWith((_) => Stream.value(null)),
          userProfileProvider.overrideWith((_) => Stream.value(null)),
          syncStatusProvider
              .overrideWith((_) => Stream.value(const SyncStatus.synced(null))),
          lastSyncedAtProvider.overrideWith((_) => Stream.value(null)),
          pendingCountProvider.overrideWith((_) => Stream.value(0)),
          failedCountProvider.overrideWith((_) => Stream.value(0)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const Scaffold(body: ProfileScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('Daily check-in'), 150);
    expect(find.text('Daily check-in'), findsOneWidget);
    expect(find.text('Check-in time'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
