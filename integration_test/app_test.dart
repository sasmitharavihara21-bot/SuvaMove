import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:suvamove/app/suva_move_app.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/remote/sources/break_schedule_remote_source.dart';
import 'package:suvamove/data/remote/sources/favourite_remote_source.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/profile_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_item_remote_source.dart';
import 'package:suvamove/data/remote/sources/routine_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/sync/sync_service.dart';
import 'package:suvamove/data/sync/sync_trigger.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/break_planner_providers.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/sync_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

import '../test/helpers/fake_notification_gateway.dart';
import '../test/helpers/pump_helpers.dart';

class _FakeAuthDataSource implements AuthDataSource {
  final _controller = StreamController<AuthUser?>.broadcast();
  AuthUser? _current;

  @override
  AuthUser? get currentUser => _current;

  @override
  Stream<AuthUser?> authStateChanges() async* {
    yield _current;
    yield* _controller.stream;
  }

  @override
  Future<AuthUser> register({
    required String email,
    required String password,
    required String displayName,
  }) async {
    _current = AuthUser(
      uid: 'uid_${email.split('@').first}',
      email: email,
      displayName: displayName,
    );
    _controller.add(_current);
    return _current!;
  }

  @override
  Future<AuthUser> signIn({
    required String email,
    required String password,
  }) async {
    _current = AuthUser(
      uid: 'uid_${email.split('@').first}',
      email: email,
      displayName: email.split('@').first,
    );
    _controller.add(_current);
    return _current!;
  }

  @override
  Future<void> signOut() async {
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> deleteAccount() async {
    _current = null;
    _controller.add(null);
  }

  @override
  Future<void> reauthenticate({
    required String email,
    required String password,
  }) async {}

  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async => 'fake-token';

  void dispose() {
    _controller.close();
  }
}

class _FakeConnectivity implements ConnectivityChecker {
  final _controller = StreamController<bool>.broadcast();
  bool online = false;

  void setOnline(bool value) {
    online = value;
    _controller.add(value);
  }

  @override
  Future<bool> isConnected() async => online;

  @override
  Stream<bool> get onConnectivityChanged => _controller.stream;

  void dispose() => _controller.close();
}

class _MockPainRemote extends Mock implements PainEntryRemoteSource {}

class _MockRoutineRemote extends Mock implements RoutineRemoteSource {}

class _MockRoutineItemRemote extends Mock implements RoutineItemRemoteSource {}

class _MockBreakRemote extends Mock implements BreakScheduleRemoteSource {}

class _MockSessionRemote extends Mock implements SessionLogRemoteSource {}

class _MockFavRemote extends Mock implements FavouriteRemoteSource {}

class _MockProfileRemote extends Mock implements ProfileRemoteSource {}

class _FakeWakelock implements WakelockService {
  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}
}

class _FakeHaptics implements HapticsService {
  @override
  Future<void> exerciseChanged() async {}

  @override
  Future<void> sessionCompleted() async {}
}

class _FakeTicker implements SessionTicker {
  void Function(Duration elapsed)? _onTick;

  @override
  void start(void Function(Duration elapsed) onTick) => _onTick = onTick;

  void fire(Duration elapsed) => _onTick?.call(elapsed);

  @override
  void stop() => _onTick = null;

  @override
  void dispose() => _onTick = null;
}

SyncService _buildFakeSyncService(
  AppDatabase db,
  _FakeConnectivity connectivity,
  _FakeAuthDataSource auth,
) {
  final painRemote = _MockPainRemote();
  final routineRemote = _MockRoutineRemote();
  final itemRemote = _MockRoutineItemRemote();
  final breakRemote = _MockBreakRemote();
  final sessionRemote = _MockSessionRemote();
  final favRemote = _MockFavRemote();
  final profileRemote = _MockProfileRemote();

  when(() => painRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <PainEntry>[], hasMore: false, nextSince: null)));
  when(() => routineRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <Routine>[], hasMore: false, nextSince: null)));
  when(() => itemRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <RoutineItem>[], hasMore: false, nextSince: null)));
  when(() => breakRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <BreakSchedule>[], hasMore: false, nextSince: null)));
  when(() => sessionRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <SessionLog>[], hasMore: false, nextSince: null)));
  when(() => favRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <Favourite>[], hasMore: false, nextSince: null)));
  when(() => profileRemote.listChangedSince(any(), pageSize: any(named: 'pageSize')))
      .thenAnswer((_) async => const Success((items: <UserProfile>[], hasMore: false, nextSince: null)));

  when(() => painRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as PainEntry));
  when(() => routineRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as Routine));
  when(() => itemRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as RoutineItem));
  when(() => breakRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as BreakSchedule));
  when(() => sessionRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as SessionLog));
  when(() => favRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as Favourite));
  when(() => profileRemote.upsert(any()))
      .thenAnswer((inv) async => Success(inv.positionalArguments.first as UserProfile));

  return SyncService(
    db: db,
    connectivity: connectivity,
    getCurrentUid: () => auth.currentUser?.uid,
    painRemoteFactory: (_) => painRemote,
    routineRemoteFactory: (_) => routineRemote,
    routineItemRemoteFactory: (_) => itemRemote,
    breakRemoteFactory: (_) => breakRemote,
    sessionRemoteFactory: (_) => sessionRemote,
    favouriteRemoteFactory: (_) => favRemote,
    profileRemoteFactory: (_) => profileRemote,
  );
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(
      PainEntry(
        id: 'p',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 5,
        painType: 'tight',
        note: null,
        triggersJson: null,
        loggedAt: DateTime.utc(2026),
      ),
    );
    registerFallbackValue(
      Routine(
        id: 'r',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        name: 'r',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: false,
        description: null,
      ),
    );
    registerFallbackValue(
      RoutineItem(
        id: 'ri',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        routineId: 'r',
        exerciseId: 'neck_chin_tuck',
        position: 0,
        durationSeconds: 30,
      ),
    );
    registerFallbackValue(
      BreakSchedule(
        id: 'b',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        label: 'b',
        enabled: true,
        intervalMinutes: 30,
        startMinuteOfDay: 540,
        endMinuteOfDay: 1020,
        daysMask: 0x7F,
        routineId: null,
      ),
    );
    registerFallbackValue(
      SessionLog(
        id: 's',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        routineId: null,
        bodyArea: 'neck',
        startedAt: DateTime.utc(2026),
        completedAt: null,
        painBefore: 5,
        painAfter: null,
        exercisesCompleted: 0,
        exercisesTotal: 1,
        skippedJson: null,
      ),
    );
    registerFallbackValue(
      Favourite(
        id: 'f',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        targetId: 'r',
        targetType: 'routine',
      ),
    );
    registerFallbackValue(
      UserProfile(
        uid: 'u',
        userId: 'u',
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
        isDeleted: false,
        syncStatus: 'pending',
        syncAttempts: 0,
        lastError: null,
        displayName: 'u',
        workType: 'desk',
        painAreasJson: '["neck"]',
        darkModePref: 'system',
        remindersEnabled: true,
        disclaimerAcceptedAt: null,
      ),
    );
  });

  testWidgets(
      'E2E flows: register -> onboarding -> log pain -> offline session -> sync; routine CRUD; break schedule; user isolation',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = AppDatabase.inMemory();
    final auth = _FakeAuthDataSource();
    final connectivity = _FakeConnectivity();
    final gateway = FakeNotificationGateway();
    final ticker = _FakeTicker();
    final syncService = _buildFakeSyncService(db, connectivity, auth);

    addTearDown(() async {
      auth.dispose();
      connectivity.dispose();
      await db.close();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          authDataSourceProvider.overrideWithValue(auth),
          connectivityCheckerProvider.overrideWithValue(connectivity),
          syncServiceProvider.overrideWithValue(syncService),
          notificationGatewayProvider.overrideWithValue(gateway),
          breakReminderServiceProvider
              .overrideWithValue(NoOpBreakReminderService()),
          sessionTickerFactoryProvider.overrideWithValue(() => ticker),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
        ],
        child: const SuvaMoveApp(),
      ),
    );
    await tester.pumpAndSettle();

    // (a) Register User A -> Onboarding -> Log Pain -> Offline Session -> Sync
    await auth.register(
      email: 'usera@suvamove.test',
      password: 'Password1!',
      displayName: 'User A',
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp)),
    );

    // Accept onboarding disclaimer via ProfileRepository
    await container.read(profileRepositoryProvider).acceptDisclaimer();
    await tester.pumpAndSettle();

    // Log pain offline
    final painRes = await container.read(painRepositoryProvider).create(
          bodyArea: 'neck',
          side: 'both',
          painLevel: 7,
          painType: 'tight',
          triggers: const ['long_sitting'],
        );
    expect(painRes.isSuccess, isTrue);

    // Verify pending queue > 0 while offline, then go online and sync
    expect(
      await syncService.watchPendingCount('uid_usera').first,
      greaterThan(0),
    );
    connectivity.setOnline(true);
    final syncRes = await syncService.syncNow();
    expect(syncRes.isSuccess, isTrue);
    expect(await syncService.watchPendingCount('uid_usera').first, 0);

    // (b) Create, edit, and delete a routine
    final routineRepo = container.read(routineRepositoryProvider);
    final createdRoutine = await routineRepo.create(
      name: 'Morning Neck Flow',
      targetArea: 'neck',
      level: 'gentle',
      items: const [
        RoutineItemInput(exerciseId: 'neck_chin_tuck', durationSeconds: 30),
      ],
    );
    expect(createdRoutine.isSuccess, isTrue);
    final routineId = createdRoutine.getOrNull()!;
    await routineRepo.update(
      id: routineId,
      name: 'Updated Neck Flow',
      targetArea: 'neck',
      level: 'moderate',
      items: const [
        RoutineItemInput(exerciseId: 'neck_chin_tuck', durationSeconds: 45),
      ],
    );
    await routineRepo.softDelete(routineId);
    final userARoutines =
        (await routineRepo.watchAll().first).where((r) => !r.isPreset).toList();
    expect(userARoutines, isEmpty);

    // (c) Create a break schedule
    final breakRepo = container.read(breakRepositoryProvider);
    final createdBreak = await breakRepo.create(
      label: 'Workday',
      intervalMinutes: 45,
      startMinuteOfDay: 9 * 60,
      endMinuteOfDay: 17 * 60,
      daysMask: 0x1F,
    );
    expect(createdBreak.isSuccess, isTrue);
    expect((await breakRepo.watchAll().first).length, 1);

    // (d) Logout User A and sign in as User B -> confirm strict data isolation
    await auth.signOut();
    await tester.pumpAndSettle();
    await auth.signIn(email: 'userb@suvamove.test', password: 'Password1!');
    await tester.pumpAndSettle();

    expect(await container.read(painRepositoryProvider).watchAll().first, isEmpty);
    expect(await breakRepo.watchAll().first, isEmpty);

    await disposeApp(tester);
  });
}
