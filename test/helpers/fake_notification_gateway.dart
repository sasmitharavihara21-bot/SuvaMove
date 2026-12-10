import 'package:suvamove/core/notifications/notification_gateway.dart';

/// Recorded scheduled notification entry inside [FakeNotificationGateway].
class ScheduledNotificationCall {
  /// Creates a [ScheduledNotificationCall].
  const ScheduledNotificationCall({
    required this.id,
    required this.title,
    required this.body,
    required this.when,
    this.payload,
    this.includeBreakActions = false,
    this.repeatDaily = false,
  });

  final int id;
  final String title;
  final String body;
  final DateTime when;
  final String? payload;
  final bool includeBreakActions;
  final bool repeatDaily;
}

/// In-memory fake [NotificationGateway] for deterministic unit and widget tests.
class FakeNotificationGateway implements NotificationGateway {
  bool initialized = false;
  void Function(String? payload)? _onTap;
  NotificationPermissionStatus permissionStatus =
      NotificationPermissionStatus.granted;
  NotificationPermissionStatus requestResult =
      NotificationPermissionStatus.granted;
  String? initialLaunchPayload;
  bool throwOnSchedule = false;
  bool openedSettings = false;
  int cancelAllCount = 0;

  final Map<int, ScheduledNotificationCall> scheduled = {};
  final List<int> cancelledIds = [];

  @override
  Future<void> initialize({
    required void Function(String? payload) onNotificationTap,
  }) async {
    initialized = true;
    _onTap = onNotificationTap;
  }

  @override
  Future<NotificationPermissionStatus> requestPermission() async {
    permissionStatus = requestResult;
    return requestResult;
  }

  @override
  Future<NotificationPermissionStatus> checkPermissionStatus() async {
    return permissionStatus;
  }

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
    if (throwOnSchedule) {
      throw StateError('Simulated notification schedule failure');
    }
    scheduled[id] = ScheduledNotificationCall(
      id: id,
      title: title,
      body: body,
      when: when,
      payload: payload,
      includeBreakActions: includeBreakActions,
      repeatDaily: repeatDaily,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelledIds.add(id);
    scheduled.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCount++;
    scheduled.clear();
  }

  @override
  Future<List<int>> pendingIds() async => scheduled.keys.toList();

  @override
  Future<String?> launchPayload() async => initialLaunchPayload;

  @override
  Future<bool> openSettings() async {
    openedSettings = true;
    return true;
  }

  /// Simulates the user tapping a notification while the app is running.
  void simulateTap(String? payload) {
    _onTap?.call(payload);
  }
}
