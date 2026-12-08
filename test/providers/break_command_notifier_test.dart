import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

import '../helpers/fake_notification_gateway.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BreakCommandNotifier CRUD + restore reschedules notifications',
      () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final seedRes = await SeedService(db).seed();
    expect(seedRes.isSuccess, isTrue);
    final summary = (seedRes as Success<SeedSummary>).value;
    expect(summary.insertedExercises, greaterThan(0));
    expect(summary.insertedRoutines, greaterThan(0));

    final gateway = FakeNotificationGateway();
    final now = DateTime(2026, 5, 4, 8, 30); // Monday

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserProvider.overrideWithValue(
          const AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex'),
        ),
        syncRequesterProvider.overrideWithValue(const NoOpSyncRequester()),
        clockProvider.overrideWithValue(() => now),
        notificationGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);

    final notifier = container.read(breakCommandProvider.notifier);

    final createRes = await notifier.create(
      label: 'Workday',
      intervalMinutes: 60,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 11 * 60,
      daysMask: 1 << 0,
    );
    expect(createRes.isSuccess, isTrue);
    final id = (createRes as dynamic).value as String;
    expect(gateway.scheduled.length, 3);

    final updateRes = await notifier.updateSchedule(
      id: id,
      label: 'Workday updated',
      intervalMinutes: 30,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 10 * 60,
      daysMask: 1 << 0,
    );
    expect(updateRes.isSuccess, isTrue);
    expect(gateway.scheduled.length, 3); // 9:00, 9:30, 10:00

    final disableRes = await notifier.setEnabled(id, false);
    expect(disableRes.isSuccess, isTrue);
    expect(gateway.scheduled, isEmpty);

    final enableRes = await notifier.setEnabled(id, true);
    expect(enableRes.isSuccess, isTrue);
    expect(gateway.scheduled.length, 3);

    final deleteRes = await notifier.softDelete(id);
    expect(deleteRes.isSuccess, isTrue);
    expect(gateway.scheduled, isEmpty);

    final restoreRes = await notifier.restore(id);
    expect(restoreRes.isSuccess, isTrue);
    expect(gateway.scheduled.length, 3);
  });
}
