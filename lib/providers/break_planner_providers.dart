import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/core/notifications/break_reminder_service.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/notifications/notification_service.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';
import 'package:suvamove/providers/domain_providers.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

/// Provides the platform [NotificationGateway].
final notificationGatewayProvider = Provider<NotificationGateway>((ref) {
  return FlutterLocalNotificationsGateway();
});

/// Provides [NotificationService] and disposes it when the container disposes.
final notificationServiceProvider = Provider<NotificationService>((ref) {
  final service = NotificationService(
    gateway: ref.watch(notificationGatewayProvider),
    clock: ref.watch(clockProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Provides [BreakReminderService] to synchronize enabled break schedules with
/// local OS notifications.
final breakReminderServiceProvider = Provider<BreakReminderService>((ref) {
  return BreakReminderService(
    gateway: ref.watch(notificationGatewayProvider),
    breakRepository: ref.watch(breakRepositoryProvider),
    routineRepository: ref.watch(routineRepositoryProvider),
    areRemindersEnabled: () =>
        ref.read(profileProvider).asData?.value?.remindersEnabled ?? true,
    clock: ref.watch(clockProvider),
  );
});

/// Notifier tracking runtime notification permission status.
class NotificationPermissionNotifier
    extends AsyncNotifier<NotificationPermissionStatus> {
  @override
  Future<NotificationPermissionStatus> build() async {
    final res =
        await ref.read(notificationServiceProvider).checkPermissionStatus();
    return res.fold(
      onSuccess: (status) => status,
      onFailure: (_) => NotificationPermissionStatus.unknown,
    );
  }

  /// Refreshes the OS notification permission status.
  Future<NotificationPermissionStatus> refresh() async {
    final res =
        await ref.read(notificationServiceProvider).checkPermissionStatus();
    final status = res.fold(
      onSuccess: (s) => s,
      onFailure: (_) => NotificationPermissionStatus.unknown,
    );
    state = AsyncData(status);
    return status;
  }

  /// Requests OS notification permission and updates state.
  Future<NotificationPermissionStatus> request() async {
    final res = await ref.read(notificationServiceProvider).requestPermission();
    final status = res.fold(
      onSuccess: (s) => s,
      onFailure: (_) => NotificationPermissionStatus.unknown,
    );
    state = AsyncData(status);
    return status;
  }

  /// Opens OS notification settings for the app.
  Future<bool> openSettings() async {
    final res = await ref.read(notificationServiceProvider).openSettings();
    return res.fold(onSuccess: (opened) => opened, onFailure: (_) => false);
  }
}

/// Provides [NotificationPermissionNotifier].
final notificationPermissionProvider = AsyncNotifierProvider<
    NotificationPermissionNotifier, NotificationPermissionStatus>(
  NotificationPermissionNotifier.new,
);

/// Emits the current time every minute to refresh next-break countdowns.
final breakTickerProvider = StreamProvider<DateTime>((ref) {
  final clock = ref.watch(clockProvider);
  return Stream.periodic(const Duration(minutes: 1), (_) => clock());
});

/// Tracks local calendar days (`YYYY-MM-DD`) where the user tapped
/// `"Skip today"` on the Next break card without altering any schedule.
class SkippedBreakDaysNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};

  /// Formats [date] as a local `YYYY-MM-DD` key.
  static String dayKey(DateTime date) {
    final local = date.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }

  /// Marks [now]'s local calendar day as skipped.
  void skipToday(DateTime now) {
    state = {...state, dayKey(now)};
  }
}

/// Provides [SkippedBreakDaysNotifier].
final skippedBreakDaysProvider =
    NotifierProvider<SkippedBreakDaysNotifier, Set<String>>(
  SkippedBreakDaysNotifier.new,
);

/// ViewModel state for [BreakPlannerScreen].
class BreakPlannerViewState {
  /// Creates a [BreakPlannerViewState].
  const BreakPlannerViewState({
    required this.schedules,
    required this.nextBreak,
    required this.nextBreakRoutineName,
    required this.remindersEnabled,
    required this.permissionStatus,
    required this.routineNamesById,
    required this.now,
    this.skippedToday = false,
  });

  /// All non-deleted user break schedules.
  final List<BreakSchedule> schedules;

  /// Soonest upcoming break across enabled schedules, or `null` if none.
  final UpcomingBreak? nextBreak;

  /// Friendly name of the linked routine for [nextBreak], if any.
  final String? nextBreakRoutineName;

  /// Whether reminders are enabled in the user profile.
  final bool remindersEnabled;

  /// Current OS notification permission status.
  final NotificationPermissionStatus permissionStatus;

  /// Lookup map of `routineId -> routine.name`.
  final Map<String, String> routineNamesById;

  /// Current timestamp used for countdown calculation.
  final DateTime now;

  /// Whether the user chose `"Skip today"` for the current calendar day.
  final bool skippedToday;
}

/// Computes [BreakPlannerViewState] reactively from schedules, routines,
/// profile settings, permission state, and the 1-minute ticker.
final breakPlannerProvider = Provider<AsyncValue<BreakPlannerViewState>>((ref) {
  final schedulesAsync = ref.watch(breaksProvider);
  final routines = ref.watch(routineLibraryProvider).asData?.value ?? const [];
  final profile = ref.watch(profileProvider).asData?.value;
  final permission = ref.watch(notificationPermissionProvider).asData?.value ??
      NotificationPermissionStatus.unknown;
  final tickerNow = ref.watch(breakTickerProvider).asData?.value;
  final now = tickerNow ?? ref.watch(clockProvider)();
  final scheduler = ref.watch(breakSchedulerProvider);
  final skippedDays = ref.watch(skippedBreakDaysProvider);

  return schedulesAsync.whenData((schedules) {
    final routineNames = <String, String>{
      for (final r in routines) r.id: r.name,
    };
    final remindersEnabled = profile?.remindersEnabled ?? true;
    final isSkippedToday =
        skippedDays.contains(SkippedBreakDaysNotifier.dayKey(now));

    final specs = schedules
        .map(
          (s) => BreakScheduleSpec(
            id: s.id,
            label: s.label,
            enabled: s.enabled,
            intervalMinutes: s.intervalMinutes,
            startMinuteOfDay: s.startMinuteOfDay,
            endMinuteOfDay: s.endMinuteOfDay,
            daysMask: s.daysMask,
            routineId: s.routineId,
          ),
        )
        .toList();

    final searchFrom = isSkippedToday
        ? DateTime(now.year, now.month, now.day).add(const Duration(days: 1))
        : now;
    final nextBreak =
        remindersEnabled ? scheduler.nextBreakAcross(specs, searchFrom) : null;
    final nextRoutineName = nextBreak?.routineId != null
        ? routineNames[nextBreak!.routineId!]
        : null;

    return BreakPlannerViewState(
      schedules: schedules,
      nextBreak: nextBreak,
      nextBreakRoutineName: nextRoutineName,
      remindersEnabled: remindersEnabled,
      permissionStatus: permission,
      routineNamesById: routineNames,
      now: now,
      skippedToday: isSkippedToday,
    );
  });
});
