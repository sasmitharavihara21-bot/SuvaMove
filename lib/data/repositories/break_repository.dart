import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/break_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

/// Offline-first repository for movement break reminder schedules.
class BreakRepository {
  /// Creates a [BreakRepository].
  BreakRepository({
    required this.breakDao,
    required this.getCurrentUserId,
    required this.uuid,
    required this.clock,
    required this.syncRequester,
  });

  /// Local Drift DAO.
  final BreakDao breakDao;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// UUID v4 generator.
  final Uuid uuid;

  /// UTC clock provider.
  final DateTime Function() clock;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches all non-deleted break schedules for the current user.
  Stream<List<BreakSchedule>> watchAll() {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return breakDao.watchAll(uid);
  }

  /// Watches enabled, non-deleted break schedules for the current user.
  Stream<List<BreakSchedule>> watchEnabled() {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return breakDao.watchEnabled(uid);
  }

  /// Creates a new break schedule after validation and requests sync.
  Future<Result<String>> create({
    required String label,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
    String? routineId,
    bool enabled = true,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final validation = _validate(
      label: label,
      intervalMinutes: intervalMinutes,
      startMinuteOfDay: startMinuteOfDay,
      endMinuteOfDay: endMinuteOfDay,
      daysMask: daysMask,
    );
    if (validation != null) return Failure(validation);

    try {
      final now = clock().toUtc();
      final id = uuid.v4();
      await breakDao.insertSchedule(
        BreakSchedulesCompanion.insert(
          id: id,
          userId: uid,
          createdAt: now,
          updatedAt: now,
          syncStatus: Value(SyncStatus.pending.value),
          label: label.trim(),
          intervalMinutes: intervalMinutes,
          startMinuteOfDay: startMinuteOfDay,
          endMinuteOfDay: endMinuteOfDay,
          daysMask: daysMask,
          routineId: Value(routineId),
          enabled: Value(enabled),
        ),
      );
      syncRequester.requestSync();
      return Success(id);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Updates an existing break schedule after validation and requests sync.
  Future<Result<void>> update({
    required String id,
    required String label,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
    String? routineId,
    bool enabled = true,
  }) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());

    final validation = _validate(
      label: label,
      intervalMinutes: intervalMinutes,
      startMinuteOfDay: startMinuteOfDay,
      endMinuteOfDay: endMinuteOfDay,
      daysMask: daysMask,
    );
    if (validation != null) return Failure(validation);

    try {
      await breakDao.updateSchedule(
        BreakSchedulesCompanion(
          id: Value(id),
          label: Value(label.trim()),
          intervalMinutes: Value(intervalMinutes),
          startMinuteOfDay: Value(startMinuteOfDay),
          endMinuteOfDay: Value(endMinuteOfDay),
          daysMask: Value(daysMask),
          routineId: Value(routineId),
          enabled: Value(enabled),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Soft-deletes a break schedule by [id] and requests sync.
  Future<Result<void>> softDelete(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());
    try {
      await breakDao.softDelete(id);
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Restores a soft-deleted break schedule by [id] and requests sync.
  Future<Result<void>> restore(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());
    try {
      await breakDao.restore(id);
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Enables or disables a break schedule by [id] and requests sync.
  Future<Result<void>> setEnabled(String id, bool enabled) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());
    try {
      await breakDao.setEnabled(id, enabled);
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Returns all enabled, non-deleted break schedules for the current user.
  Future<List<BreakSchedule>> getEnabled() async {
    final uid = _uid();
    if (uid == null) return const [];
    return breakDao.getEnabled(uid);
  }

  ValidationFailure? _validate({
    required String label,
    required int intervalMinutes,
    required int startMinuteOfDay,
    required int endMinuteOfDay,
    required int daysMask,
  }) {
    final errors = <String, String>{};
    final trimmedLabel = label.trim();
    final labelErr = Validators.requiredField(trimmedLabel, fieldName: 'Label');
    if (labelErr != null) {
      errors['label'] = labelErr;
    } else if (trimmedLabel.length < 2 || trimmedLabel.length > 30) {
      errors['label'] = 'Label must be 2–30 characters.';
    }

    final intervalErr = Validators.breakInterval(intervalMinutes);
    if (intervalErr != null) errors['intervalMinutes'] = intervalErr;

    final timeErr = Validators.endAfterStart(startMinuteOfDay, endMinuteOfDay);
    if (timeErr != null) errors['timeWindow'] = timeErr;

    if (daysMask <= 0 || (daysMask & 0x7F) == 0) {
      errors['daysMask'] = 'Select at least one weekday.';
    }

    if (errors.isEmpty) return null;
    return ValidationFailure(fieldErrors: errors);
  }
}
