import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';

/// No-op [BreakReminderService] for widget tests that boot [SuvaMoveApp] or
/// [HomeShell] without scheduling real OS notifications.
class NoOpBreakReminderService implements BreakReminderService {
  @override
  Future<Result<void>> reschedule() async => const Success(null);

  @override
  Future<Result<void>> rescheduleDailyCheckIn({
    required bool enabled,
    required int hour,
    required int minute,
  }) async =>
      const Success(null);

  @override
  Future<Result<void>> cancelAll() async => const Success(null);
}

/// Unmounts the widget tree and advances fake time by 1 ms so Drift's
/// `StreamQueryStore.markAsClosed` zero-duration timer fires before teardown.
Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(milliseconds: 1));
}
