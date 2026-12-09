import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/sync/sync_models.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/data/sync/sync_trigger.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/remote_providers.dart';

/// Provides the [ConnectivityChecker] implementation.
final connectivityCheckerProvider = Provider<ConnectivityChecker>((ref) {
  return ConnectivityPlusChecker();
});

/// Provides the singleton [SyncService] and disposes it on container teardown.
final syncServiceProvider = Provider<SyncService>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final connectivity = ref.watch(connectivityCheckerProvider);
  final client = ref.watch(firestoreRestClientProvider);

  final service = SyncService(
    db: db,
    connectivity: connectivity,
    getCurrentUid: () => ref.read(currentUserProvider)?.uid,
    painRemoteFactory: (uid) => PainEntryRemoteSource(client: client, uid: uid),
    routineRemoteFactory: (uid) => RoutineRemoteSource(client: client, uid: uid),
    routineItemRemoteFactory: (uid) =>
        RoutineItemRemoteSource(client: client, uid: uid),
    breakRemoteFactory: (uid) =>
        BreakScheduleRemoteSource(client: client, uid: uid),
    sessionRemoteFactory: (uid) =>
        SessionLogRemoteSource(client: client, uid: uid),
    favouriteRemoteFactory: (uid) =>
        FavouriteRemoteSource(client: client, uid: uid),
    profileRemoteFactory: (uid) => ProfileRemoteSource(client: client, uid: uid),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Streams the count of local unsynced rows for the signed-in user.
final pendingCountProvider = StreamProvider<int>((ref) {
  final user = ref.watch(authStateProvider).asData?.value;
  if (user == null) {
    return Stream<int>.value(0);
  }
  return ref.watch(syncServiceProvider).watchPendingCount(user.uid);
});

/// Streams the count of local `failed` sync rows for the signed-in user.
final failedCountProvider = StreamProvider<int>((ref) {
  final user = ref.watch(authStateProvider).asData?.value;
  if (user == null) {
    return Stream<int>.value(0);
  }
  return ref.watch(syncServiceProvider).watchFailedCount(user.uid);
});

/// Streams the most recent sync timestamp across all collections.
final lastSyncedAtProvider = StreamProvider<DateTime?>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return db.select(db.syncMeta).watch().map((rows) {
    DateTime? latest;
    for (final row in rows) {
      final ts = row.lastSyncedAt?.toUtc();
      if (ts != null && (latest == null || ts.isAfter(latest))) {
        latest = ts;
      }
    }
    return latest;
  });
});

/// Combines connectivity, [SyncService] state, and pending count into [SyncStatus].
final syncStatusProvider = StreamProvider<SyncStatus>((ref) {
  final connectivity = ref.watch(connectivityCheckerProvider);
  final service = ref.watch(syncServiceProvider);

  final controller = StreamController<SyncStatus>.broadcast();
  var isOnline = true;
  var serviceStatus = service.currentStatus;
  var pendingCount = ref.read(pendingCountProvider).asData?.value ?? 0;
  DateTime? lastSyncedAt = ref.read(lastSyncedAtProvider).asData?.value;

  void emitCombined() {
    if (controller.isClosed) return;
    if (!isOnline) {
      controller.add(const SyncStatus.offline());
      return;
    }
    if (serviceStatus is SyncStatusSyncing ||
        serviceStatus is SyncStatusError) {
      controller.add(serviceStatus);
      return;
    }
    if (pendingCount > 0) {
      controller.add(SyncStatus.pending(pendingCount));
      return;
    }
    final syncedTs = serviceStatus is SyncStatusSynced
        ? ((serviceStatus as SyncStatusSynced).lastSyncedAt ?? lastSyncedAt)
        : lastSyncedAt;
    controller.add(SyncStatus.synced(syncedTs));
  }

  final subConn = connectivity.onConnectivityChanged.listen((online) {
    isOnline = online;
    emitCombined();
  });
  final subService = service.statusStream.listen((status) {
    serviceStatus = status;
    emitCombined();
  });
  final subPending = ref.listen<AsyncValue<int>>(pendingCountProvider, (_, next) {
    pendingCount = next.asData?.value ?? 0;
    emitCombined();
  });
  final subLastSynced =
      ref.listen<AsyncValue<DateTime?>>(lastSyncedAtProvider, (_, next) {
    lastSyncedAt = next.asData?.value;
    emitCombined();
  });

  connectivity.isConnected().then((online) {
    isOnline = online;
    emitCombined();
  });
  emitCombined();

  ref.onDispose(() async {
    await subConn.cancel();
    await subService.cancel();
    subPending.close();
    subLastSynced.close();
    await controller.close();
  });

  return controller.stream;
});
