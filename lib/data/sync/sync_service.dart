import 'dart:async';

import 'package:drift/drift.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart' as local_sync;
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_trigger.dart';

/// Signature for creating a [PainEntryRemoteSource] for a given UID.
typedef PainRemoteFactory = PainEntryRemoteSource Function(String uid);

/// Signature for creating a [RoutineRemoteSource] for a given UID.
typedef RoutineRemoteFactory = RoutineRemoteSource Function(String uid);

/// Signature for creating a [RoutineItemRemoteSource] for a given UID.
typedef RoutineItemRemoteFactory = RoutineItemRemoteSource Function(String uid);

/// Signature for creating a [BreakScheduleRemoteSource] for a given UID.
typedef BreakRemoteFactory = BreakScheduleRemoteSource Function(String uid);

/// Signature for creating a [SessionLogRemoteSource] for a given UID.
typedef SessionRemoteFactory = SessionLogRemoteSource Function(String uid);

/// Signature for creating a [FavouriteRemoteSource] for a given UID.
typedef FavouriteRemoteFactory = FavouriteRemoteSource Function(String uid);

/// Signature for creating a [ProfileRemoteSource] for a given UID.
typedef ProfileRemoteFactory = ProfileRemoteSource Function(String uid);

/// Coordinates offline-first push/pull synchronization between Drift and
/// Firestore REST remote sources.
class SyncService {
  /// Creates a [SyncService] with injectable dependencies for testing.
  SyncService({
    required this.db,
    required this.connectivity,
    required this.getCurrentUid,
    required this.painRemoteFactory,
    required this.routineRemoteFactory,
    required this.routineItemRemoteFactory,
    required this.breakRemoteFactory,
    required this.sessionRemoteFactory,
    required this.favouriteRemoteFactory,
    required this.profileRemoteFactory,
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    Duration debounceDuration = const Duration(seconds: 2),
    Duration periodicInterval = const Duration(minutes: 15),
  })  : _clock = clock ?? (() => DateTime.now().toUtc()),
        _delay = delay ?? Future<void>.delayed {
    _trigger = SyncTrigger(
      connectivity: connectivity,
      onSyncRequested: ({bool resetFailed = false}) async {
        await syncNow(manual: resetFailed);
      },
      localWriteStream: _watchPendingWrites,
      debounceDuration: debounceDuration,
      periodicInterval: periodicInterval,
    );
  }

  /// Exponential backoff delays (in seconds) across 5 retry attempts.
  static const List<int> backoffSeconds = [2, 4, 8, 16, 32];

  /// Maximum number of push attempts per row before marking `failed`.
  static const int maxPushAttempts = 5;

  /// Local Drift database (single source of truth).
  final AppDatabase db;

  /// Network connectivity checker.
  final ConnectivityChecker connectivity;

  /// Returns the currently signed-in user's UID, or `null`.
  final String? Function() getCurrentUid;

  /// Factory for [PainEntryRemoteSource].
  final PainRemoteFactory painRemoteFactory;

  /// Factory for [RoutineRemoteSource].
  final RoutineRemoteFactory routineRemoteFactory;

  /// Factory for [RoutineItemRemoteSource].
  final RoutineItemRemoteFactory routineItemRemoteFactory;

  /// Factory for [BreakScheduleRemoteSource].
  final BreakRemoteFactory breakRemoteFactory;

  /// Factory for [SessionLogRemoteSource].
  final SessionRemoteFactory sessionRemoteFactory;

  /// Factory for [FavouriteRemoteSource].
  final FavouriteRemoteFactory favouriteRemoteFactory;

  /// Factory for [ProfileRemoteSource].
  final ProfileRemoteFactory profileRemoteFactory;

  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;

  late final SyncTrigger _trigger;
  final StreamController<SyncStatus> _statusController =
      StreamController<SyncStatus>.broadcast();

  SyncStatus _currentStatus = const SyncStatus.synced(null);
  bool _isSyncing = false;
  bool _runAgain = false;
  bool _runAgainResetFailed = false;
  Future<Result<SyncSummary>>? _inFlightSync;

  /// Live stream of [SyncStatus] updates.
  Stream<SyncStatus> get statusStream => _statusController.stream;

  /// Most recently emitted [SyncStatus].
  SyncStatus get currentStatus => _currentStatus;

  /// Starts automatic sync triggers for [uid].
  Future<void> start(String uid) => _trigger.start(uid);

  /// Stops all timers, connectivity listeners, and pending debounces.
  void stop() {
    _trigger.stop();
    _runAgain = false;
    _runAgainResetFailed = false;
    _emitStatus(const SyncStatus.synced(null));
  }

  /// Disposes internal stream resources and stops triggers.
  Future<void> dispose() async {
    stop();
    await _statusController.close();
  }

  /// Runs a full push-then-pull sync cycle. Overlapping calls coalesce into
  /// at most one follow-up cycle.
  Future<Result<SyncSummary>> syncNow({bool manual = true}) {
    if (_isSyncing) {
      _runAgain = true;
      if (manual) {
        _runAgainResetFailed = true;
      }
      return _inFlightSync ??
          Future.value(
            const Success(
              SyncSummary(
                pushed: 0,
                pulled: 0,
                conflictsResolved: 0,
                failed: 0,
                duration: Duration.zero,
              ),
            ),
          );
    }

    final future = _executeSyncLoop(manual: manual);
    _inFlightSync = future;
    return future;
  }

  Future<Result<SyncSummary>> _executeSyncLoop({required bool manual}) async {
    _isSyncing = true;
    var nextResetFailed = manual;
    late Result<SyncSummary> lastResult;

    try {
      do {
        _runAgain = false;
        _runAgainResetFailed = false;
        lastResult = await _runSingleCycle(resetFailed: nextResetFailed);
        nextResetFailed = _runAgainResetFailed;
      } while (_runAgain);
    } finally {
      _isSyncing = false;
      _inFlightSync = null;
    }

    return lastResult;
  }

  Future<Result<SyncSummary>> _runSingleCycle({required bool resetFailed}) async {
    final startTime = _clock();
    final uid = getCurrentUid();
    if (uid == null || uid.isEmpty) {
      const failure = UnauthorizedFailure(
        message: 'Sign in to sync your progress.',
      );
      _emitStatus(const SyncStatus.error(failure));
      return const Failure(failure);
    }

    try {
      final online = await connectivity.isConnected();
      if (!online) {
        _emitStatus(const SyncStatus.offline());
        return const Failure(NetworkFailure());
      }

      if (resetFailed) {
        await _resetFailedRows(uid);
      }

      var pushed = 0;
      var pulled = 0;
      var conflicts = 0;
      var failed = 0;

      // 1. Push phase in dependency order.
      _emitStatus(const SyncStatus.syncing('Uploading local changes...'));
      final pushRes = await _pushAll(uid);
      switch (pushRes) {
        case Failure(:final failure):
          if (failure is NetworkFailure || failure is TimeoutFailure) {
            _emitStatus(const SyncStatus.offline());
          } else {
            _emitStatus(SyncStatus.error(failure));
          }
          return Failure(failure);
        case Success(:final value):
          pushed = value.pushed;
          failed = value.failed;
      }

      // 2. Pull phase per collection.
      _emitStatus(const SyncStatus.syncing('Checking for updates...'));
      final pullRes = await _pullAll(uid);
      switch (pullRes) {
        case Failure(:final failure):
          if (failure is NetworkFailure || failure is TimeoutFailure) {
            _emitStatus(const SyncStatus.offline());
          } else {
            _emitStatus(SyncStatus.error(failure));
          }
          return Failure(failure);
        case Success(:final value):
          pulled = value.pulled;
          conflicts = value.conflicts;
      }

      final now = _clock();
      final pendingRemaining = await countPending(uid);
      if (pendingRemaining > 0) {
        _emitStatus(SyncStatus.pending(pendingRemaining));
      } else {
        _emitStatus(SyncStatus.synced(now));
      }

      final elapsed = _clock().difference(startTime);
      final summary = SyncSummary(
        pushed: pushed,
        pulled: pulled,
        conflictsResolved: conflicts,
        failed: failed,
        duration: elapsed.isNegative ? Duration.zero : elapsed,
      );
      AppLogger.info('Sync completed: $summary');
      return Success(summary);
    } catch (error, stackTrace) {
      final failure = ErrorMapper.map(error, stackTrace);
      if (failure is NetworkFailure || failure is TimeoutFailure) {
        _emitStatus(const SyncStatus.offline());
      } else {
        _emitStatus(SyncStatus.error(failure));
      }
      return Failure(failure);
    }
  }

  Future<Result<({int pushed, int failed})>> _pushAll(String uid) async {
    var totalPushed = 0;
    var totalFailed = 0;

    final profileRemote = profileRemoteFactory(uid);
    final routineRemote = routineRemoteFactory(uid);
    final itemRemote = routineItemRemoteFactory(uid);
    final breakRemote = breakRemoteFactory(uid);
    final painRemote = painRemoteFactory(uid);
    final sessionRemote = sessionRemoteFactory(uid);
    final favRemote = favouriteRemoteFactory(uid);

    // 1. profile
    final pRes = await _pushCollection<UserProfile>(
      loadPending: () async => (await db.profileDao.getPending())
          .where((r) => r.uid == uid)
          .toList(),
      idOf: (r) => r.uid,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.userProfiles)..where((t) => t.uid.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: profileRemote.upsert,
      markSynced: db.profileDao.markSynced,
      markFailed: db.profileDao.markFailed,
    );
    if (pRes is Failure<({int pushed, int failed})>) return pRes;
    totalPushed += (pRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += pRes.value.failed;

    // 2. routines (skip presets)
    final rRes = await _pushCollection<Routine>(
      loadPending: () async => (await db.routineDao.getPendingRoutines())
          .where((r) => r.userId == uid && !r.isPreset)
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.routines)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: routineRemote.upsert,
      markSynced: db.routineDao.markRoutineSynced,
      markFailed: db.routineDao.markRoutineFailed,
    );
    if (rRes is Failure<({int pushed, int failed})>) return rRes;
    totalPushed += (rRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += rRes.value.failed;

    // 3. routine_items (only for user routines)
    final presetRoutineIds = (await (db.select(db.routines)
              ..where((t) => t.isPreset.equals(true)))
            .get())
        .map((r) => r.id)
        .toSet();
    final riRes = await _pushCollection<RoutineItem>(
      loadPending: () async => (await db.routineDao.getPendingItems())
          .where(
            (r) => r.userId == uid && !presetRoutineIds.contains(r.routineId),
          )
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.routineItems)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: itemRemote.upsert,
      markSynced: db.routineDao.markItemSynced,
      markFailed: db.routineDao.markItemFailed,
    );
    if (riRes is Failure<({int pushed, int failed})>) return riRes;
    totalPushed += (riRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += riRes.value.failed;

    // 4. break_schedules
    final bRes = await _pushCollection<BreakSchedule>(
      loadPending: () async => (await db.breakDao.getPending())
          .where((r) => r.userId == uid)
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.breakSchedules)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: breakRemote.upsert,
      markSynced: db.breakDao.markSynced,
      markFailed: db.breakDao.markFailed,
    );
    if (bRes is Failure<({int pushed, int failed})>) return bRes;
    totalPushed += (bRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += bRes.value.failed;

    // 5. pain_entries
    final peRes = await _pushCollection<PainEntry>(
      loadPending: () async => (await db.painDao.getPending())
          .where((r) => r.userId == uid)
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.painEntries)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: painRemote.upsert,
      markSynced: db.painDao.markSynced,
      markFailed: db.painDao.markFailed,
    );
    if (peRes is Failure<({int pushed, int failed})>) return peRes;
    totalPushed += (peRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += peRes.value.failed;

    // 6. session_logs
    final sRes = await _pushCollection<SessionLog>(
      loadPending: () async => (await db.sessionDao.getPending())
          .where((r) => r.userId == uid)
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.sessionLogs)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: sessionRemote.upsert,
      markSynced: db.sessionDao.markSynced,
      markFailed: db.sessionDao.markFailed,
    );
    if (sRes is Failure<({int pushed, int failed})>) return sRes;
    totalPushed += (sRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += sRes.value.failed;

    // 7. favourites
    final fRes = await _pushCollection<Favourite>(
      loadPending: () async => (await db.favouriteDao.getPending())
          .where((r) => r.userId == uid)
          .toList(),
      idOf: (r) => r.id,
      updatedAtOf: (r) => r.updatedAt,
      loadLatestUpdatedAt: (id) async =>
          (await (db.select(db.favourites)..where((t) => t.id.equals(id)))
                  .getSingleOrNull())
              ?.updatedAt,
      upsertRemote: favRemote.upsert,
      markSynced: db.favouriteDao.markSynced,
      markFailed: db.favouriteDao.markFailed,
    );
    if (fRes is Failure<({int pushed, int failed})>) return fRes;
    totalPushed += (fRes as Success<({int pushed, int failed})>).value.pushed;
    totalFailed += fRes.value.failed;

    return Success((pushed: totalPushed, failed: totalFailed));
  }

  Future<Result<({int pushed, int failed})>> _pushCollection<T>({
    required Future<List<T>> Function() loadPending,
    required String Function(T row) idOf,
    required DateTime Function(T row) updatedAtOf,
    required Future<DateTime?> Function(String id) loadLatestUpdatedAt,
    required Future<Result<T>> Function(T row) upsertRemote,
    required Future<int> Function(String id) markSynced,
    required Future<int> Function(String id, String error) markFailed,
  }) async {
    final rows = await loadPending();
    var pushed = 0;
    var failed = 0;

    for (final row in rows) {
      final id = idOf(row);
      final beforeUpdatedAt = updatedAtOf(row).toUtc();
      var succeeded = false;

      for (var attempt = 1; attempt <= maxPushAttempts; attempt++) {
        final res = await upsertRemote(row);
        if (res is Success<T>) {
          final currentUpdatedAt = (await loadLatestUpdatedAt(id))?.toUtc();
          if (currentUpdatedAt != null && currentUpdatedAt == beforeUpdatedAt) {
            await markSynced(id);
          }
          pushed++;
          succeeded = true;
          break;
        }

        final failure = (res as Failure<T>).failure;
        if (failure is NetworkFailure ||
            failure is TimeoutFailure ||
            failure is UnauthorizedFailure) {
          // Stop push phase early without burning attempts on offline/auth.
          return Failure(failure);
        }

        await markFailed(id, failure.message);
        if (attempt < maxPushAttempts) {
          await _delay(Duration(seconds: backoffSeconds[attempt - 1]));
        }
      }

      if (!succeeded) {
        failed++;
      }
    }

    return Success((pushed: pushed, failed: failed));
  }

  Future<Result<({int pulled, int conflicts})>> _pullAll(String uid) async {
    var totalPulled = 0;
    var totalConflicts = 0;

    final profileRemote = profileRemoteFactory(uid);
    final routineRemote = routineRemoteFactory(uid);
    final itemRemote = routineItemRemoteFactory(uid);
    final breakRemote = breakRemoteFactory(uid);
    final painRemote = painRemoteFactory(uid);
    final sessionRemote = sessionRemoteFactory(uid);
    final favRemote = favouriteRemoteFactory(uid);

    final steps = <Future<Result<({int pulled, int conflicts})>> Function()>[
      () => _pullCollection<UserProfile>(
            collection: ProfileRemoteSource.collectionName,
            fetchPage: (since) => profileRemote.listChangedSince(since),
            idOf: (r) => r.uid,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.userProfiles)
                  ..where((t) => t.uid.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.profileDao.upsertFromRemote,
          ),
      () => _pullCollection<Routine>(
            collection: RoutineRemoteSource.collectionName,
            fetchPage: (since) => routineRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.routines)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.routineDao.upsertRoutineFromRemote,
          ),
      () => _pullCollection<RoutineItem>(
            collection: RoutineItemRemoteSource.collectionName,
            fetchPage: (since) => itemRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.routineItems)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.routineDao.upsertItemFromRemote,
          ),
      () => _pullCollection<BreakSchedule>(
            collection: BreakScheduleRemoteSource.collectionName,
            fetchPage: (since) => breakRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.breakSchedules)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.breakDao.upsertFromRemote,
          ),
      () => _pullCollection<PainEntry>(
            collection: PainEntryRemoteSource.collectionName,
            fetchPage: (since) => painRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.painEntries)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.painDao.upsertFromRemote,
          ),
      () => _pullCollection<SessionLog>(
            collection: SessionLogRemoteSource.collectionName,
            fetchPage: (since) => sessionRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.sessionLogs)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.sessionDao.upsertFromRemote,
          ),
      () => _pullCollection<Favourite>(
            collection: FavouriteRemoteSource.collectionName,
            fetchPage: (since) => favRemote.listChangedSince(since),
            idOf: (r) => r.id,
            updatedAtOf: (r) => r.updatedAt,
            isDeletedOf: (r) => r.isDeleted,
            findLocal: (id) => (db.select(db.favourites)
                  ..where((t) => t.id.equals(id)))
                .getSingleOrNull(),
            localUpdatedAtOf: (r) => r.updatedAt,
            upsertLocal: db.favouriteDao.upsertFromRemote,
          ),
    ];

    for (final step in steps) {
      final res = await step();
      if (res is Failure<({int pulled, int conflicts})>) {
        return res;
      }
      final val = (res as Success<({int pulled, int conflicts})>).value;
      totalPulled += val.pulled;
      totalConflicts += val.conflicts;
    }

    return Success((pulled: totalPulled, conflicts: totalConflicts));
  }

  Future<Result<({int pulled, int conflicts})>> _pullCollection<T>({
    required String collection,
    required Future<Result<({List<T> items, bool hasMore, DateTime? nextSince})>>
        Function(DateTime? since)
        fetchPage,
    required String Function(T row) idOf,
    required DateTime Function(T row) updatedAtOf,
    required bool Function(T row) isDeletedOf,
    required Future<T?> Function(String id) findLocal,
    required DateTime Function(T local) localUpdatedAtOf,
    required Future<bool> Function(T remote) upsertLocal,
  }) async {
    var cursor = await db.syncMetaDao.getLastSynced(collection);
    var pulled = 0;
    var conflicts = 0;
    DateTime? maxUpdatedAt;

    while (true) {
      final pageRes = await fetchPage(cursor);
      if (pageRes
          is Failure<({List<T> items, bool hasMore, DateTime? nextSince})>) {
        return Failure(pageRes.failure);
      }

      final page =
          (pageRes as Success<({List<T> items, bool hasMore, DateTime? nextSince})>)
              .value;

      for (final remote in page.items) {
        final remoteUpdated = updatedAtOf(remote).toUtc();
        if (maxUpdatedAt == null || remoteUpdated.isAfter(maxUpdatedAt)) {
          maxUpdatedAt = remoteUpdated;
        }

        final id = idOf(remote);
        final local = await findLocal(id);

        if (isDeletedOf(remote) && local == null) {
          // Tombstone for missing local row: ignore safely.
          continue;
        }

        if (local != null) {
          final localUpdated = localUpdatedAtOf(local).toUtc();
          if (remoteUpdated != localUpdated) {
            conflicts++;
          }
        }

        final applied = await upsertLocal(remote);
        if (applied) {
          pulled++;
        }
      }

      if (!page.hasMore || page.nextSince == null) {
        break;
      }
      if (cursor != null && !page.nextSince!.isAfter(cursor)) {
        break;
      }
      cursor = page.nextSince;
    }

    if (maxUpdatedAt != null) {
      await db.syncMetaDao.setLastSynced(
        collection,
        maxUpdatedAt.subtract(const Duration(seconds: 2)),
      );
    }

    return Success((pulled: pulled, conflicts: conflicts));
  }

  Future<void> _resetFailedRows(String uid) async {
    final failedValue = local_sync.SyncStatus.failed.value;
    final pendingValue = local_sync.SyncStatus.pending.value;

    await (db.update(db.userProfiles)
          ..where(
            (t) => t.uid.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      UserProfilesCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.routines)
          ..where(
            (t) =>
                t.userId.equals(uid) &
                t.isPreset.equals(false) &
                t.syncStatus.equals(failedValue),
          ))
        .write(
      RoutinesCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.routineItems)
          ..where(
            (t) => t.userId.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      RoutineItemsCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.breakSchedules)
          ..where(
            (t) => t.userId.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      BreakSchedulesCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.painEntries)
          ..where(
            (t) => t.userId.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      PainEntriesCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.sessionLogs)
          ..where(
            (t) => t.userId.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      SessionLogsCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
    await (db.update(db.favourites)
          ..where(
            (t) => t.userId.equals(uid) & t.syncStatus.equals(failedValue),
          ))
        .write(
      FavouritesCompanion(
        syncStatus: Value(pendingValue),
        syncAttempts: const Value(0),
      ),
    );
  }

  /// Counts total unsynced rows for [uid] across all synced tables.
  Future<int> countPending(String uid) async {
    final synced = local_sync.SyncStatus.synced.value;
    final profiles = await (db.select(db.userProfiles)
          ..where((t) => t.uid.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    final routines = await (db.select(db.routines)
          ..where(
            (t) =>
                t.userId.equals(uid) &
                t.isPreset.equals(false) &
                t.syncStatus.isNotValue(synced),
          ))
        .get();
    final items = await (db.select(db.routineItems)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    final breaks = await (db.select(db.breakSchedules)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    final pain = await (db.select(db.painEntries)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    final sessions = await (db.select(db.sessionLogs)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    final favs = await (db.select(db.favourites)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.isNotValue(synced)))
        .get();
    return profiles.length +
        routines.length +
        items.length +
        breaks.length +
        pain.length +
        sessions.length +
        favs.length;
  }

  /// Watches total pending rows across all synced tables for [uid].
  Stream<int> watchPendingCount(String uid) {
    final controller = StreamController<int>.broadcast();
    final subs = <StreamSubscription<dynamic>>[];

    Future<void> emitCount() async {
      if (!controller.isClosed) {
        controller.add(await countPending(uid));
      }
    }

    controller.onListen = () {
      emitCount();
      final pending = local_sync.SyncStatus.pending.value;
      subs.addAll([
        (db.select(db.userProfiles)
              ..where((t) => t.uid.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.routines)
              ..where(
                (t) =>
                    t.userId.equals(uid) &
                    t.isPreset.equals(false) &
                    t.syncStatus.equals(pending),
              ))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.routineItems)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.breakSchedules)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.painEntries)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.sessionLogs)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.favourites)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(pending)))
            .watch()
            .listen((_) => emitCount()),
      ]);
    };

    controller.onCancel = () async {
      for (final sub in subs) {
        await sub.cancel();
      }
      subs.clear();
    };

    return controller.stream;
  }

  /// Counts rows marked `failed` for [uid] across all synced tables.
  Future<int> countFailed(String uid) async {
    final failed = local_sync.SyncStatus.failed.value;
    final profiles = await (db.select(db.userProfiles)
          ..where((t) => t.uid.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    final routines = await (db.select(db.routines)
          ..where(
            (t) =>
                t.userId.equals(uid) &
                t.isPreset.equals(false) &
                t.syncStatus.equals(failed),
          ))
        .get();
    final items = await (db.select(db.routineItems)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    final breaks = await (db.select(db.breakSchedules)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    final pain = await (db.select(db.painEntries)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    final sessions = await (db.select(db.sessionLogs)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    final favs = await (db.select(db.favourites)
          ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
        .get();
    return profiles.length +
        routines.length +
        items.length +
        breaks.length +
        pain.length +
        sessions.length +
        favs.length;
  }

  /// Watches total `failed` rows across all synced tables for [uid].
  Stream<int> watchFailedCount(String uid) {
    final controller = StreamController<int>.broadcast();
    final subs = <StreamSubscription<dynamic>>[];

    Future<void> emitCount() async {
      if (!controller.isClosed) {
        controller.add(await countFailed(uid));
      }
    }

    controller.onListen = () {
      emitCount();
      final failed = local_sync.SyncStatus.failed.value;
      subs.addAll([
        (db.select(db.userProfiles)
              ..where((t) => t.uid.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.routines)
              ..where(
                (t) =>
                    t.userId.equals(uid) &
                    t.isPreset.equals(false) &
                    t.syncStatus.equals(failed),
              ))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.routineItems)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.breakSchedules)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.painEntries)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.sessionLogs)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
        (db.select(db.favourites)
              ..where((t) => t.userId.equals(uid) & t.syncStatus.equals(failed)))
            .watch()
            .listen((_) => emitCount()),
      ]);
    };

    controller.onCancel = () async {
      for (final sub in subs) {
        await sub.cancel();
      }
      subs.clear();
    };

    return controller.stream;
  }

  Stream<void> _watchPendingWrites(String uid) {
    return watchPendingCount(uid).where((count) => count > 0).map((_) {});
  }

  void _emitStatus(SyncStatus status) {
    _currentStatus = status;
    if (!_statusController.isClosed) {
      _statusController.add(status);
    }
  }
}
