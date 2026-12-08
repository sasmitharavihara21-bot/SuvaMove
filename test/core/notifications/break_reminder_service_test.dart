import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';
import 'package:suvamove/core/notifications/notification_service.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:uuid/uuid.dart';

import '../../helpers/fake_notification_gateway.dart';

void main() {
  late AppDatabase db;
  late BreakRepository breakRepo;
  late RoutineRepository routineRepo;
  late FakeNotificationGateway gateway;
  late bool remindersEnabled;
  late DateTime now;
  late BreakReminderService service;

  setUp(() async {
    db = AppDatabase.inMemory();
    await SeedService(db).seed();
    now = DateTime(2026, 5, 4, 8, 30); // Monday
    remindersEnabled = true;

    breakRepo = BreakRepository(
      breakDao: db.breakDao,
      getCurrentUserId: () => 'u1',
      uuid: const Uuid(),
      clock: () => now.toUtc(),
      syncRequester: const NoOpSyncRequester(),
    );
    routineRepo = RoutineRepository(
      db: db,
      getCurrentUserId: () => 'u1',
      uuid: const Uuid(),
      clock: () => now.toUtc(),
      syncRequester: const NoOpSyncRequester(),
    );
    gateway = FakeNotificationGateway();
    service = BreakReminderService(
      gateway: gateway,
      breakRepository: breakRepo,
      routineRepository: routineRepo,
      areRemindersEnabled: () => remindersEnabled,
      clock: () => now,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('reschedule cancels old, schedules new, and avoids duplicates on repeat',
      () async {
    final created = await breakRepo.create(
      label: 'Workday',
      intervalMinutes: 60,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 11 * 60,
      daysMask: 1 << 0,
    );
    final id = (created as dynamic).value as String;

    final firstRes = await service.reschedule();
    expect(firstRes.isSuccess, isTrue);
    final firstCount = gateway.scheduled.length;
    expect(firstCount, 3); // 9:00, 10:00, 11:00

    // Repeated reschedule must not duplicate.
    final secondRes = await service.reschedule();
    expect(secondRes.isSuccess, isTrue);
    expect(gateway.scheduled.length, firstCount);

    // Disable -> reschedule clears notifications.
    await breakRepo.setEnabled(id, false);
    await service.reschedule();
    expect(gateway.scheduled, isEmpty);

    // Re-enable -> delete -> reschedule clears notifications.
    await breakRepo.setEnabled(id, true);
    await service.reschedule();
    expect(gateway.scheduled.length, 3);

    await breakRepo.softDelete(id);
    await service.reschedule();
    expect(gateway.scheduled, isEmpty);
  });

  test('cancels everything when reminders are off or on logout (cancelAll)',
      () async {
    await breakRepo.create(
      label: 'Workday',
      intervalMinutes: 60,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 11 * 60,
      daysMask: BreakScheduler.everyDayMask,
    );
    await service.reschedule();
    expect(gateway.scheduled, isNotEmpty);

    remindersEnabled = false;
    await service.reschedule();
    expect(gateway.scheduled, isEmpty);

    remindersEnabled = true;
    await service.reschedule();
    expect(gateway.scheduled, isNotEmpty);

    final cancelRes = await service.cancelAll();
    expect(cancelRes.isSuccess, isTrue);
    expect(gateway.scheduled, isEmpty);
  });

  test('handles gateway schedule failure without throwing', () async {
    await breakRepo.create(
      label: 'Workday',
      intervalMinutes: 60,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 11 * 60,
      daysMask: BreakScheduler.everyDayMask,
    );
    gateway.throwOnSchedule = true;

    final res = await service.reschedule();
    expect(res.isFailure, isTrue);
  });

  test('NotificationService payload routing guards signed-out state', () async {
    final notifService = NotificationService(
      gateway: gateway,
      clock: () => now,
    );
    await notifService.initialize();

    final received = <String>[];
    final sub = notifService.tapRoutineIds.listen(received.add);

    gateway.simulateTap(jsonEncode({'type': 'break', 'routineId': 'r_123'}));
    gateway.simulateTap(
      jsonEncode({'type': 'break', 'routineId': 'quick-reset'}),
    );
    await Future<void>.delayed(Duration.zero);

    expect(received, ['r_123', 'quick-reset']);

    expect(
      NotificationService.resolveRouteForRoutineId(
        routineId: 'r_123',
        isSignedIn: true,
        hasAcceptedDisclaimer: true,
      ),
      '/session/r_123',
    );
    expect(
      NotificationService.resolveRouteForRoutineId(
        routineId: 'quick-reset',
        isSignedIn: true,
        hasAcceptedDisclaimer: true,
      ),
      '/session/quick-reset',
    );
    expect(
      NotificationService.resolveRouteForRoutineId(
        routineId: 'r_123',
        isSignedIn: false,
        hasAcceptedDisclaimer: true,
      ),
      isNull,
    );
    expect(
      NotificationService.resolveRouteForRoutineId(
        routineId: 'r_123',
        isSignedIn: true,
        hasAcceptedDisclaimer: false,
      ),
      isNull,
    );

    await sub.cancel();
    await notifService.dispose();
  });
}
