import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/validators.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/daos/pain_dao.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

/// Offline-first repository for user pain check-ins backed by [PainDao].
class PainRepository {
  /// Creates a [PainRepository].
  PainRepository({
    required this.painDao,
    required this.getCurrentUserId,
    required this.uuid,
    required this.clock,
    required this.syncRequester,
  });

  /// Local Drift DAO.
  final PainDao painDao;

  /// Returns the signed-in user's ID, or `null`.
  final String? Function() getCurrentUserId;

  /// UUID v4 generator.
  final Uuid uuid;

  /// UTC clock provider.
  final DateTime Function() clock;

  /// Debounced sync requester.
  final SyncRequester syncRequester;

  String? _uid() => getCurrentUserId();

  /// Watches all non-deleted pain entries for the current user, newest first.
  Stream<List<PainEntry>> watchAll() {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return painDao.watchAll(uid);
  }

  /// Watches non-deleted pain entries filtered by [bodyArea].
  Stream<List<PainEntry>> watchByArea(String bodyArea) {
    final uid = _uid();
    if (uid == null) return Stream.value(const []);
    return painDao.watchByDateRangeAndArea(uid, bodyArea: bodyArea);
  }

  /// Watches the latest non-deleted pain entry per body area.
  Stream<Map<String, PainEntry>> watchLatestPerArea() {
    final uid = _uid();
    if (uid == null) return Stream.value(const {});
    return painDao.watchAll(uid).map((rows) {
      final latest = <String, PainEntry>{};
      for (final row in rows) {
        latest.putIfAbsent(row.bodyArea, () => row);
      }
      return latest;
    });
  }

  /// Searches pain entries by optional date range and [bodyArea].
  Future<Result<List<PainEntry>>> search({
    DateTime? from,
    DateTime? to,
    String? bodyArea,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());
    try {
      final rows = await painDao.getByDateRangeAndArea(
        uid,
        from: from,
        to: to,
        bodyArea: bodyArea,
      );
      return Success(rows);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Validates and inserts a new pain entry as `pending`, then requests sync.
  Future<Result<String>> create({
    required String bodyArea,
    required String side,
    required int painLevel,
    required String painType,
    String? note,
    DateTime? loggedAt,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final now = clock().toUtc();
    final effectiveLoggedAt = (loggedAt ?? now).toUtc();
    final validation = _validate(
      bodyArea: bodyArea,
      side: side,
      painLevel: painLevel,
      painType: painType,
      note: note,
      loggedAt: effectiveLoggedAt,
      now: now,
    );
    if (validation != null) return Failure(validation);

    try {
      final id = uuid.v4();
      final trimmedNote = note?.trim();
      await painDao.insertEntry(
        PainEntriesCompanion.insert(
          id: id,
          userId: uid,
          createdAt: now,
          updatedAt: now,
          syncStatus: Value(SyncStatus.pending.value),
          bodyArea: bodyArea.trim(),
          side: side.trim(),
          painLevel: painLevel,
          painType: painType.trim(),
          note: Value(
            (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
          ),
          loggedAt: effectiveLoggedAt,
        ),
      );
      syncRequester.requestSync();
      return Success(id);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Validates and updates an existing pain entry as `pending`, then requests sync.
  Future<Result<void>> update({
    required String id,
    required String bodyArea,
    required String side,
    required int painLevel,
    required String painType,
    String? note,
    DateTime? loggedAt,
  }) async {
    final uid = _uid();
    if (uid == null) return const Failure(UnauthorizedFailure());

    final now = clock().toUtc();
    final effectiveLoggedAt = (loggedAt ?? now).toUtc();
    final validation = _validate(
      bodyArea: bodyArea,
      side: side,
      painLevel: painLevel,
      painType: painType,
      note: note,
      loggedAt: effectiveLoggedAt,
      now: now,
    );
    if (validation != null) return Failure(validation);

    try {
      final trimmedNote = note?.trim();
      await painDao.updateEntry(
        PainEntriesCompanion(
          id: Value(id),
          bodyArea: Value(bodyArea.trim()),
          side: Value(side.trim()),
          painLevel: Value(painLevel),
          painType: Value(painType.trim()),
          note: Value(
            (trimmedNote == null || trimmedNote.isEmpty) ? null : trimmedNote,
          ),
          loggedAt: Value(effectiveLoggedAt),
        ),
      );
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Soft-deletes a pain entry by [id] and requests sync.
  Future<Result<void>> softDelete(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());
    try {
      await painDao.softDelete(id);
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  /// Restores a soft-deleted pain entry by [id] and requests sync.
  Future<Result<void>> restore(String id) async {
    if (_uid() == null) return const Failure(UnauthorizedFailure());
    try {
      await painDao.restore(id);
      syncRequester.requestSync();
      return const Success(null);
    } catch (e, st) {
      return Failure(ErrorMapper.map(e, st));
    }
  }

  ValidationFailure? _validate({
    required String bodyArea,
    required String side,
    required int painLevel,
    required String painType,
    required String? note,
    required DateTime loggedAt,
    required DateTime now,
  }) {
    final errors = <String, String>{};
    final areaErr = Validators.requiredField(bodyArea, fieldName: 'Body area');
    if (areaErr != null) errors['bodyArea'] = areaErr;
    final sideErr = Validators.requiredField(side, fieldName: 'Side');
    if (sideErr != null) errors['side'] = sideErr;
    final painErr = Validators.painLevel(painLevel);
    if (painErr != null) errors['painLevel'] = painErr;
    final typeErr = Validators.requiredField(painType, fieldName: 'Pain type');
    if (typeErr != null) errors['painType'] = typeErr;
    final noteErr = Validators.notes(note);
    if (noteErr != null) errors['note'] = noteErr;
    if (loggedAt.isAfter(now)) {
      errors['loggedAt'] = 'Logged time cannot be in the future.';
    }
    if (errors.isEmpty) return null;
    return ValidationFailure(fieldErrors: errors);
  }
}
