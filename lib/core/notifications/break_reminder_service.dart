import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/notifications/notification_gateway.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/repositories/break_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/domain/services/break_notification_planner.dart';
import 'package:suvamove/domain/services/break_scheduler.dart';

/// Synchronizes enabled local break schedules with OS scheduled notifications.
class BreakReminderService {
  /// Creates a [BreakReminderService].
  BreakReminderService({
    required this._gateway,
    required this._breakRepository,
    required this._routineRepository,
    required this._areRemindersEnabled,
    required this._clock,
    this._planner = const BreakNotificationPlanner(),
  });

  final NotificationGateway _gateway;
  final BreakRepository _breakRepository;
  final RoutineRepository _routineRepository;
  final bool Function() _areRemindersEnabled;
  final DateTime Function() _clock;
  final BreakNotificationPlanner _planner;

  final Set<int> _plannedIds = <int>{};
  Future<Result<void>>? _inFlight;

  /// Cancels previously planned break notifications and schedules the next
  /// 48 hours of reminders from enabled schedules.
  ///
  /// Never throws; failures are returned as [Failure] and logged via [AppLogger].
  Future<Result<void>> reschedule() {
    final pending = _inFlight;
    if (pending != null) {
      return pending.then((_) => _runReschedule());
    }
    final future = _runReschedule();
    _inFlight = future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
      }
    });
    return _inFlight!;
  }

  Future<Result<void>> _runReschedule() async {
    try {
      await _cancelPreviouslyPlanned();

      if (!_areRemindersEnabled()) {
        return const Success(null);
      }

      final schedules = await _breakRepository.getEnabled();
      if (schedules.isEmpty) {
        return const Success(null);
      }

      final routines = await _routineRepository.watchAll().first;
      final routineNames = <String, String>{
        for (final r in routines) r.id: r.name,
      };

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

      final plan = _planner.plan(
        schedules: specs,
        now: _clock(),
        routineNames: routineNames,
      );

      for (final item in plan) {
        await _gateway.schedule(
          id: item.id,
          title: item.title,
          body: item.body,
          when: item.scheduledAt,
          payload: item.payload,
        );
        _plannedIds.add(item.id);
      }

      return const Success(null);
    } catch (e, st) {
      AppLogger.error('BreakReminderService.reschedule failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }

  Future<void> _cancelPreviouslyPlanned() async {
    final existingIds = await _gateway.pendingIds();
    final toCancel = <int>{..._plannedIds, ...existingIds};
    for (final id in toCancel) {
      await _gateway.cancel(id);
    }
    _plannedIds.clear();
  }

  /// Cancels all scheduled break notifications (e.g. on logout or reminders off).
  ///
  /// Never throws; failures are returned as [Failure] and logged via [AppLogger].
  Future<Result<void>> cancelAll() async {
    try {
      await _gateway.cancelAll();
      _plannedIds.clear();
      return const Success(null);
    } catch (e, st) {
      AppLogger.error('BreakReminderService.cancelAll failed', e, st);
      return Failure(ErrorMapper.map(e, st));
    }
  }
}
