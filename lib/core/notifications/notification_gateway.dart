import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Action IDs attached to break reminder notifications.
abstract final class NotificationActionIds {
  /// Opens the linked routine or Quick Reset immediately.
  static const String startNow = 'start_now';

  /// Schedules one extra reminder 10 minutes later in the background.
  static const String snooze10Min = 'snooze_10';
}

/// Top-level background isolate callback invoked by `flutter_local_notifications`
/// when the user taps a non-UI notification action (such as `"Snooze 10 min"`).
@pragma('vm:entry-point')
Future<void> suvamoveBackgroundNotificationHandler(
  NotificationResponse response,
) async {
  await handleBreakNotificationAction(
    actionId: response.actionId,
    payload: response.payload,
    gateway: FlutterLocalNotificationsGateway(),
    now: DateTime.now(),
  );
}

/// Handles a notification action (e.g. `"Snooze 10 min"`) using [gateway].
Future<void> handleBreakNotificationAction({
  required String? actionId,
  required String? payload,
  required NotificationGateway gateway,
  required DateTime now,
}) async {
  if (actionId != NotificationActionIds.snooze10Min) return;
  try {
    await gateway.initialize(onNotificationTap: (_) {});
    await gateway.schedule(
      id: BreakNotificationPlanner.snoozeNotificationId,
      title: 'Snoozed break',
      body: 'Time for your movement break',
      when: now.add(const Duration(minutes: 10)),
      payload: payload,
      includeBreakActions: true,
    );
  } catch (error, stackTrace) {
    AppLogger.error('Failed to handle break snooze action', error, stackTrace);
  }
}

/// Runtime notification permission status for break alerts.
enum NotificationPermissionStatus {
  /// Notifications are allowed by the OS.
  granted,

  /// Notifications are denied / disabled at OS level.
  denied,

  /// Status could not be determined or permission was permanently denied.
  unknown,
}

/// Platform abstraction over local notification scheduling and permissions.
abstract class NotificationGateway {
  /// Initializes the underlying notification plugin, timezone database,
  /// Android notification channel, and tap callback.
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  });

  /// Requests runtime notification permission (POST_NOTIFICATIONS on Android 13+).
  Future<NotificationPermissionStatus> requestPermission();

  /// Checks whether notifications are currently enabled at the OS level.
  Future<NotificationPermissionStatus> checkPermissionStatus();

  /// Schedules a single local notification at [when].
  ///
  /// Uses inexact scheduling (`AndroidScheduleMode.inexactAllowWhileIdle`) so
  /// `SCHEDULE_EXACT_ALARM` is not required; movement break reminders do not
  /// require exact-second alarm timing.
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? payload,
    bool includeBreakActions = false,
    bool repeatDaily = false,
  });

  /// Cancels a scheduled notification by [id].
  Future<void> cancel(int id);

  /// Cancels all scheduled and active notifications for this app.
  Future<void> cancelAll();

  /// Returns IDs of currently pending scheduled notifications.
  Future<List<int>> pendingIds();

  /// Returns the notification payload if the app was cold-started from a tap.
  Future<String?> launchPayload();

  /// Opens the OS notification settings page for this app.
  Future<bool> openSettings();
}

/// Production [NotificationGateway] backed by `flutter_local_notifications`.
class FlutterLocalNotificationsGateway implements NotificationGateway {
  /// Creates a [FlutterLocalNotificationsGateway].
  FlutterLocalNotificationsGateway({
    FlutterLocalNotificationsPlugin? plugin,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// Android notification channel ID for movement break reminders.
  static const String channelId = 'movement_breaks';

  /// Android notification channel display name.
  static const String channelName = 'Movement breaks';

  /// Android notification channel description.
  static const String channelDescription =
      'Scheduled reminders to take a short movement break.';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  bool _requestedOnce = false;

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    if (_initialized) return;

    await _initializeTimezone();

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const settings = InitializationSettings(android: androidInit);

    await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (response) {
        if (response.actionId == NotificationActionIds.snooze10Min) {
          handleBreakNotificationAction(
            actionId: response.actionId,
            payload: response.payload,
            gateway: this,
            now: DateTime.now(),
          );
          return;
        }
        onNotificationTap(response.payload);
      },
      onDidReceiveBackgroundNotificationResponse:
          suvamoveBackgroundNotificationHandler,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin != null) {
      await androidPlugin.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.defaultImportance,
        ),
      );
    }

    _initialized = true;
  }

  Future<void> _initializeTimezone() async {
    tz_data.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (error) {
      AppLogger.warn(
        'Failed to resolve local timezone, falling back to UTC',
        error,
      );
      tz.setLocalLocation(tz.UTC);
    }
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) {
      return NotificationPermissionStatus.unknown;
    }

    final granted = await androidPlugin.requestNotificationsPermission();
    _requestedOnce = true;
    if (granted == true) return NotificationPermissionStatus.granted;
    if (granted == false) return NotificationPermissionStatus.denied;
    return NotificationPermissionStatus.unknown;
  }

  @override
  Future<NotificationPermissionStatus> checkPermissionStatus() async {
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) {
      return NotificationPermissionStatus.unknown;
    }

    final enabled = await androidPlugin.areNotificationsEnabled();
    if (enabled == true) return NotificationPermissionStatus.granted;
    if (enabled == false) {
      return _requestedOnce
          ? NotificationPermissionStatus.denied
          : NotificationPermissionStatus.denied;
    }
    return NotificationPermissionStatus.unknown;
  }

  /// Schedules a break reminder using [AndroidScheduleMode.inexactAllowWhileIdle]
  /// so `SCHEDULE_EXACT_ALARM` is not required.
  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    String? payload,
    bool includeBreakActions = false,
    bool repeatDaily = false,
  }) async {
    final scheduledDate = tz.TZDateTime.from(when.toUtc(), tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
        actions: includeBreakActions
            ? const [
                AndroidNotificationAction(
                  NotificationActionIds.startNow,
                  'Start now',
                  showsUserInterface: true,
                ),
                AndroidNotificationAction(
                  NotificationActionIds.snooze10Min,
                  'Snooze 10 min',
                  showsUserInterface: false,
                  cancelNotification: true,
                ),
              ]
            : null,
      ),
    );

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: repeatDaily ? DateTimeComponents.time : null,
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  @override
  Future<List<int>> pendingIds() async {
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((e) => e.id).toList();
  }

  @override
  Future<String?> launchPayload() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details?.didNotificationLaunchApp == true) {
      return details?.notificationResponse?.payload;
    }
    return null;
  }

  @override
  Future<bool> openSettings() async {
    return (await _plugin.openAppNotificationSettings()) ?? false;
  }
}
