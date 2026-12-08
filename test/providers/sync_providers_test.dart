import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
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
import 'package:suvamove/providers/sync_providers.dart';

class _FakeConnectivity implements ConnectivityChecker {
  bool online = true;
  final controller = StreamController<bool>.broadcast();

  @override
  Future<bool> isConnected() async => online;

  @override
  Stream<bool> get onConnectivityChanged => controller.stream;

  void emit(bool value) {
    online = value;
    controller.add(value);
  }
}

class _MockPainRemote extends Mock implements PainEntryRemoteSource {}

class _MockRoutineRemote extends Mock implements RoutineRemoteSource {}

class _MockRoutineItemRemote extends Mock implements RoutineItemRemoteSource {}

class _MockBreakRemote extends Mock implements BreakScheduleRemoteSource {}

class _MockSessionRemote extends Mock implements SessionLogRemoteSource {}

class _MockFavouriteRemote extends Mock implements FavouriteRemoteSource {}

class _MockProfileRemote extends Mock implements ProfileRemoteSource {}

void main() {
  test('syncStatusProvider emits offline, pending(n), syncing, and synced',
      () async {
    final db = AppDatabase.inMemory();
    final conn = _FakeConnectivity();
    final painRemote = _MockPainRemote();
    final routineRemote = _MockRoutineRemote();
    final itemRemote = _MockRoutineItemRemote();
    final breakRemote = _MockBreakRemote();
    final sessionRemote = _MockSessionRemote();
    final favRemote = _MockFavouriteRemote();
    final profileRemote = _MockProfileRemote();

    when(() => profileRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => routineRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => itemRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => breakRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => sessionRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));
    when(() => favRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
        .thenAnswer((_) async => const Success((items: [], hasMore: false, nextSince: null)));

    final service = SyncService(
      db: db,
      connectivity: conn,
      getCurrentUid: () => 'u1',
      painRemoteFactory: (_) => painRemote,
      routineRemoteFactory: (_) => routineRemote,
      routineItemRemoteFactory: (_) => itemRemote,
      breakRemoteFactory: (_) => breakRemote,
      sessionRemoteFactory: (_) => sessionRemote,
      favouriteRemoteFactory: (_) => favRemote,
      profileRemoteFactory: (_) => profileRemote,
      delay: (_) async {},
    );

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        connectivityCheckerProvider.overrideWithValue(conn),
        authStateProvider.overrideWith(
          (ref) => Stream.value(const AuthUser(uid: 'u1')),
        ),
        syncServiceProvider.overrideWithValue(service),
      ],
    );

    final emitted = <SyncStatus>[];
    final sub = container.listen<AsyncValue<SyncStatus>>(
      syncStatusProvider,
      (_, next) {
        final val = next.asData?.value;
        if (val != null) emitted.add(val);
      },
      fireImmediately: true,
    );

    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(emitted.last, isA<SyncStatusSynced>());

    // Insert pending entry while offline -> emits offline.
    conn.emit(false);
    final now = DateTime.utc(2026, 3, 1);
    await db.painDao.insertEntry(
      PainEntriesCompanion.insert(
        id: 'p1',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'stiff',
        loggedAt: now,
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(emitted.last, isA<SyncStatusOffline>());

    // Back online -> pending(1).
    conn.emit(true);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(emitted.last, const SyncStatus.pending(1));

    // Sync now -> syncing then synced.
    registerFallbackValue(
      PainEntry(
        id: 'f',
        userId: 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'stiff',
        note: null,
        loggedAt: now,
      ),
    );
    when(() => painRemote.upsert(any())).thenAnswer(
      (inv) async => Success(inv.positionalArguments.first as PainEntry),
    );

    await service.syncNow();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(emitted.any((s) => s is SyncStatusSyncing), isTrue);
    expect(emitted.last, isA<SyncStatusSynced>());

    sub.close();
    container.dispose();
    await service.dispose();
    await conn.controller.close();
    await db.close();
  });
}
