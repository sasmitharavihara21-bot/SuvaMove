import 'dart:async';
import 'dart:convert';

import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';

/// Coordinates notification plugin lifecycle, permissions, and tap payloads.
class NotificationService {
  /// Creates a [NotificationService].
  NotificationService({
    required this._gateway,
    required this._clock,
  });

  final NotificationGateway _gateway;
  final DateTime Function() _clock;
  final StreamController<String> _tapController =
      StreamController<String>.broadcast();
  final StreamController<NotificationTapTarget> _targetController =
      StreamController<NotificationTapTarget>.broadcast();
  bool _initialized = false;

  /// Broadcast stream of routine IDs (`routineId` or `'quick-reset'`) from
  /// notification taps while the app is running.
  Stream<String> get tapRoutineIds => _tapController.stream;

  /// Broadcast stream of structured [NotificationTapTarget]s (breaks and
  /// daily check-ins) from notification taps while the app is running.
  Stream<NotificationTapTarget> get tapTargets => _targetController.stream;

  /// Initializes the notification gateway and listens for notification taps.
  Future<Result<void>> initialize() async {
    if (_initialized) return const Success(null);
    try {
      await _gateway.initialize(
        onNotificationTap: (payload) {
          final target = BreakNotificationPlanner.parseTapTarget(payload);
          if (target != null && !_targetController.isClosed) {
            _targetController.add(target);
          }
          final routineId = target?.routineId;
          if (routineId != null && !_tapController.isClosed) {
            _tapController.add(routineId);
          }
        },
      );
      _initialized = true;
      return const Success(null);
    } catch (e, st) {
      AppLogger.error('NotificationService initialize failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Returns the [NotificationTapTarget] if the app was cold-launched from a
  /// notification tap.
  Future<Result<NotificationTapTarget?>> consumeLaunchTarget() async {
    try {
      await initialize();
      final payload = await _gateway.launchPayload();
      return Success(BreakNotificationPlanner.parseTapTarget(payload));
    } catch (e, st) {
      AppLogger.error('Failed to read notification launch details', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Returns the routine ID if the app was cold-launched from a notification tap.
  Future<Result<String?>> consumeLaunchRoutineId() async {
    try {
      await initialize();
      final payload = await _gateway.launchPayload();
      return Success(
        BreakNotificationPlanner.parseRoutineIdFromPayload(payload),
      );
    } catch (e, st) {
      AppLogger.error('Failed to read notification launch details', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Requests notification permission from the OS.
  Future<Result<NotificationPermissionStatus>> requestPermission() async {
    try {
      await initialize();
      final status = await _gateway.requestPermission();
      return Success(status);
    } catch (e, st) {
      AppLogger.error('Notification permission request failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Checks current notification permission status without prompting.
  Future<Result<NotificationPermissionStatus>> checkPermissionStatus() async {
    try {
      await initialize();
      final status = await _gateway.checkPermissionStatus();
      return Success(status);
    } catch (e, st) {
      AppLogger.error('Notification permission check failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Opens the OS notification settings page.
  Future<Result<bool>> openSettings() async {
    try {
      return Success(await _gateway.openSettings());
    } catch (e, st) {
      AppLogger.error('Open notification settings failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Schedules a one-off debug notification 10 seconds from now.
  Future<Result<void>> scheduleDebugTestNotification() async {
    try {
      await initialize();
      final when = _clock().add(const Duration(seconds: 10));
      await _gateway.schedule(
        id: 999001,
        title: 'Time to move (Test)',
        body: 'Take a 2-minute stretch break',
        when: when,
        payload: jsonEncode({
          'type': 'break',
          'routineId': 'quick-reset',
        }),
      );
      return const Success(null);
    } catch (e, st) {
      AppLogger.error('Debug test notification failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Resolves the target route for a tapped [NotificationTapTarget], or `null`
  /// if the user is signed out or has not accepted the safety disclaimer.
  static String? resolveRouteForTarget({
    required NotificationTapTarget? target,
    required bool isSignedIn,
    required bool hasAcceptedDisclaimer,
  }) {
    if (!isSignedIn || !hasAcceptedDisclaimer || target == null) return null;
    if (target.isDailyCheckIn) return '/body';
    final routineId = target.routineId;
    if (routineId == null || routineId.isEmpty) return null;
    return '/session/$routineId';
  }

  /// Resolves the target route for a tapped notification, or `null` if the
  /// user is signed out or has not accepted the safety disclaimer.
  static String? resolveRouteForRoutineId({
    required String? routineId,
    required bool isSignedIn,
    required bool hasAcceptedDisclaimer,
  }) {
    if (!isSignedIn || !hasAcceptedDisclaimer) return null;
    if (routineId == null || routineId.isEmpty) return null;
    return '/session/$routineId';
  }

  /// Disposes internal stream controllers.
  Future<void> dispose() async {
    await _tapController.close();
    await _targetController.close();
  }
}
