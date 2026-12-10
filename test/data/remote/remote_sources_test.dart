import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';

void main() {
  final t0 = DateTime.utc(2026, 2, 1, 9, 0);
  final t1 = DateTime.utc(2026, 2, 1, 9, 30);

  void expectNoLocalSyncFields(Map<String, dynamic> map) {
    expect(map.containsKey('syncStatus'), isFalse);
    expect(map.containsKey('syncAttempts'), isFalse);
    expect(map.containsKey('lastError'), isFalse);
    expect(map.containsKey('id'), isTrue);
    expect(map.containsKey('userId'), isTrue);
    expect(map.containsKey('createdAt'), isTrue);
    expect(map.containsKey('updatedAt'), isTrue);
    expect(map.containsKey('isDeleted'), isTrue);
  }

  test('PainEntryRemoteSource round trips without local sync fields', () {
    final row = PainEntry(
      id: 'p1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 2,
      lastError: 'timeout',
      bodyArea: 'neck',
      side: 'left',
      painLevel: 6,
      painType: 'stiff',
      note: 'After desk work',
      loggedAt: t1,
    );
    final remote = PainEntryRemoteSource.toRemote(row);
    expectNoLocalSyncFields(remote);
    final restored = PainEntryRemoteSource.fromRemote('p1', remote);
    expect(restored.bodyArea, 'neck');
    expect(restored.painLevel, 6);
    expect(restored.note, 'After desk work');
    expect(restored.syncStatus, SyncStatus.synced.value);
  });

  test('RoutineRemoteSource and RoutineItemRemoteSource round trip', () {
    final routine = Routine(
      id: 'r1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 1,
      lastError: 'err',
      name: 'Morning Neck',
      targetArea: 'neck',
      level: 'gentle',
      isPreset: false,
      description: 'Quick flow',
    );
    final rMap = RoutineRemoteSource.toRemote(routine);
    expectNoLocalSyncFields(rMap);
    expect(RoutineRemoteSource.fromRemote('r1', rMap).name, 'Morning Neck');

    final item = RoutineItem(
      id: 'ri1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      routineId: 'r1',
      exerciseId: 'neck_chin_tuck',
      position: 0,
      durationSeconds: 30,
    );
    final riMap = RoutineItemRemoteSource.toRemote(item);
    expectNoLocalSyncFields(riMap);
    expect(
      RoutineItemRemoteSource.fromRemote('ri1', riMap).exerciseId,
      'neck_chin_tuck',
    );
  });

  test('BreakSchedule, SessionLog, Favourite, and Profile remote sources round trip',
      () {
    final brk = BreakSchedule(
      id: 'b1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      label: 'Hourly',
      intervalMinutes: 60,
      startMinuteOfDay: 540,
      endMinuteOfDay: 1020,
      daysMask: 31,
      routineId: null,
      enabled: true,
    );
    final bMap = BreakScheduleRemoteSource.toRemote(brk);
    expectNoLocalSyncFields(bMap);
    expect(BreakScheduleRemoteSource.fromRemote('b1', bMap).intervalMinutes, 60);

    final session = SessionLog(
      id: 's1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      routineId: 'r1',
      bodyArea: 'neck',
      startedAt: t0,
      completedAt: t1,
      painBefore: 6,
      painAfter: 3,
      exercisesCompleted: 4,
      exercisesTotal: 4,
      skippedJson: null,
    );
    final sMap = SessionLogRemoteSource.toRemote(session);
    expectNoLocalSyncFields(sMap);
    expect(SessionLogRemoteSource.fromRemote('s1', sMap).painAfter, 3);

    final fav = Favourite(
      id: 'f1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      targetId: 'r1',
      targetType: 'routine',
    );
    final fMap = FavouriteRemoteSource.toRemote(fav);
    expectNoLocalSyncFields(fMap);
    expect(FavouriteRemoteSource.fromRemote('f1', fMap).targetType, 'routine');

    final profile = UserProfile(
      uid: 'u1',
      userId: 'u1',
      createdAt: t0,
      updatedAt: t1,
      isDeleted: false,
      syncStatus: SyncStatus.pending.value,
      syncAttempts: 0,
      lastError: null,
      displayName: 'Alex',
      workType: 'desk',
      painAreasJson: '["neck"]',
      darkModePref: 'dark',
      remindersEnabled: true,
      disclaimerAcceptedAt: t1,
    );
    final pMap = ProfileRemoteSource.toRemote(profile);
    expectNoLocalSyncFields(pMap);
    final restoredProfile = ProfileRemoteSource.fromRemote('u1', pMap);
    expect(restoredProfile.uid, 'u1');
    expect(restoredProfile.darkModePref, 'dark');
    expect(restoredProfile.disclaimerAcceptedAt, t1);
  });
}
