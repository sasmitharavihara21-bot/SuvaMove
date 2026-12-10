import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/domain/models/session_plan.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/domain/services/session_plan_builder.dart';
import 'package:suvamove/presentation/session/session_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _FakeTts implements TtsService {
  _FakeTts({this.shouldFail = false});

  final bool shouldFail;
  final List<String> spoken = [];
  int stopCount = 0;
  int disposeCount = 0;

  @override
  Future<bool> speak(String text) async {
    if (shouldFail) return false;
    spoken.add(text);
    return true;
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  Future<void> dispose() async {
    disposeCount++;
    await stop();
  }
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

class _FakeWakelock implements WakelockService {
  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}
}

class _FakeHaptics implements HapticsService {
  int changedCount = 0;
  int completedCount = 0;

  @override
  Future<void> exerciseChanged() async => changedCount++;

  @override
  Future<void> sessionCompleted() async => completedCount++;
}

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this.files);
  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = Uint8List.fromList(utf8.encode(files[key]!));
    return ByteData.sublistView(bytes);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    return files[key]!;
  }
}

void main() {
  final now = DateTime.utc(2026, 6, 10, 12, 0);

  RoutineDetail makeTwoStepDetail() {
    return RoutineDetail(
      routine: Routine(
        id: 'r_sides',
        userId: 'preset',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: 'Neck & Shoulder',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: true,
        description: null,
      ),
      items: [
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i1',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'r_sides',
            exerciseId: 'neck_side_tilt',
            position: 0,
            durationSeconds: 30,
          ),
          exercise: const ExercisesTableData(
            id: 'neck_side_tilt',
            name: 'Side Neck Tilt',
            bodyArea: 'neck',
            instructions: 'Tilt ear gently toward shoulder.\nBreathe slowly.',
            durationSeconds: 30,
            difficulty: 'gentle',
            illustrationKey: 'neck_side_tilt',
            safetyNote: 'Stop if sharp.',
            contentVersion: 2,
            sidesMode: 'oneSideTwice',
          ),
        ),
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'i2',
            userId: 'preset',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: 'r_sides',
            exerciseId: 'neck_chin_tuck',
            position: 1,
            durationSeconds: 20,
          ),
          exercise: const ExercisesTableData(
            id: 'neck_chin_tuck',
            name: 'Chin Tuck',
            bodyArea: 'neck',
            instructions: 'Glide chin back gently.',
            durationSeconds: 20,
            difficulty: 'gentle',
            illustrationKey: 'neck_chin_tuck',
            safetyNote: 'Stop if sharp.',
            contentVersion: 2,
            sidesMode: 'both',
          ),
        ),
      ],
    );
  }

  SessionLog makeLog({String id = 's1', int total = 3}) {
    return SessionLog(
      id: id,
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'pending',
      syncAttempts: 0,
      lastError: null,
      routineId: 'r_sides',
      bodyArea: 'neck',
      startedAt: now,
      completedAt: null,
      painBefore: 5,
      painAfter: null,
      exercisesCompleted: 0,
      exercisesTotal: total,
      skippedJson: null,
    );
  }

  test('SessionPlanBuilder splits one-sided steps and extends by 1 minute', () {
    const builder = SessionPlanBuilder();
    final plan = builder.fromRoutine(
      routineId: 'r1',
      title: 'Test',
      bodyArea: 'neck',
      steps: const [
        SessionStep(
          exerciseId: 'e1',
          name: 'Side Tilt',
          instructions: 'Tilt gently.',
          illustrationKey: 'k1',
          safetyNote: 'Stop if sharp.',
          durationSeconds: 30,
          sidesMode: 'oneSideTwice',
        ),
        SessionStep(
          exerciseId: 'e2',
          name: 'Chin Tuck',
          instructions: 'Tuck chin.',
          illustrationKey: 'k2',
          safetyNote: 'Stop if sharp.',
          durationSeconds: 20,
          sidesMode: 'both',
        ),
      ],
    );

    // 1 one-sided (2 halves) + 1 both-sided = 3 steps total.
    expect(plan.steps.length, 3);
    expect(plan.steps[0].sideLabel, 'Left side');
    expect(plan.steps[0].durationSeconds, 15);
    expect(plan.steps[1].sideLabel, 'Right side');
    expect(plan.steps[1].durationSeconds, 15);
    expect(plan.steps[2].sideLabel, isNull);

    final extra = builder.buildOneMinuteExtension(plan);
    final totalExtra = extra.fold<int>(0, (s, e) => s + e.durationSeconds);
    expect(totalExtra, 60);
  });

  test(
      'TtsService receives expected phrases, stops on pause/skip/dispose, and handles TTS failure',
      () async {
    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final tts = _FakeTts();
    final ticker = _FakeTicker();
    final haptics = _FakeHaptics();
    final detail = makeTwoStepDetail();

    when(() => mockRoutine.watchById('r_sides'))
        .thenAnswer((_) => Stream.value(detail));
    when(
      () => mockSession.startSession(
        routineId: 'r_sides',
        bodyArea: 'neck',
        painBefore: 5,
        exercisesTotal: 3,
      ),
    ).thenAnswer((_) async => Success(makeLog()));
    when(
      () => mockSession.extendSession(
        sessionId: 's1',
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog(total: 6)));
    when(
      () => mockSession.completeSession(
        sessionId: 's1',
        painAfter: any(named: 'painAfter'),
        exercisesCompleted: any(named: 'exercisesCompleted'),
        exercisesTotal: any(named: 'exercisesTotal'),
        skippedExerciseIds: any(named: 'skippedExerciseIds'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRoutine),
        sessionRepositoryProvider.overrideWithValue(mockSession),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        sessionTickerFactoryProvider.overrideWithValue(() => ticker),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(haptics),
        ttsServiceProvider.overrideWithValue(tts),
      ],
    );

    await container.read(voiceGuidanceEnabledProvider.notifier).setEnabled(true);
    await container
        .read(voiceCountdownEnabledProvider.notifier)
        .setEnabled(true);

    final sub =
        container.listen(sessionControllerProvider('r_sides'), (_, _) {});
    await container.read(sessionControllerProvider('r_sides').future);
    final controller =
        container.read(sessionControllerProvider('r_sides').notifier);

    await controller.begin(5);
    expect(tts.spoken.last, 'Side Neck Tilt. Tilt ear gently toward shoulder.');

    // Advance to 3s remaining -> speaks Three, Two, One -> midpoint Switch sides.
    ticker.fire(const Duration(seconds: 12)); // 3s left
    expect(tts.spoken.last, 'Three');
    ticker.fire(const Duration(seconds: 1)); // 2s left
    expect(tts.spoken.last, 'Two');
    ticker.fire(const Duration(seconds: 1)); // 1s left
    expect(tts.spoken.last, 'One');
    ticker.fire(const Duration(seconds: 1)); // Switch sides!
    expect(tts.spoken.last, 'Switch sides');
    expect(haptics.changedCount, 1);

    // Pause stops speech.
    final stopsBeforePause = tts.stopCount;
    controller.pause();
    expect(tts.stopCount, stopsBeforePause + 1);
    controller.resume();

    // Finish Right side -> enters Rest. Next: Chin Tuck.
    ticker.fire(const Duration(seconds: 15));
    expect(tts.spoken.last, 'Rest. Next: Chin Tuck');

    // Finish Rest -> starts Chin Tuck.
    ticker.fire(const Duration(seconds: 3));
    expect(tts.spoken.last, 'Chin Tuck. Glide chin back gently.');

    // Skip due to pain -> stops speech, records skippedExerciseIds, completes.
    controller.skipPainful();
    final afterSkip =
        container.read(sessionControllerProvider('r_sides')).asData!.value;
    expect(afterSkip.machine.phase, SessionPhase.completed);
    expect(afterSkip.machine.skippedExerciseIds, ['neck_chin_tuck']);
    expect(tts.spoken.last, 'Well done');

    // Add 1 minute extends the same session without creating a new SessionLog.
    await controller.addOneMinute();
    verify(
      () => mockSession.startSession(
        routineId: any(named: 'routineId'),
        bodyArea: any(named: 'bodyArea'),
        painBefore: any(named: 'painBefore'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).called(1);
    verify(
      () => mockSession.extendSession(
        sessionId: 's1',
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).called(1);

    // Dispose stops speech.
    final stopsBeforeDispose = tts.stopCount;
    sub.close();
    container.dispose();
    expect(tts.stopCount, greaterThan(stopsBeforeDispose));
  });

  test('TTS failure sets voiceUnavailableHint silently without crashing',
      () async {
    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final failingTts = _FakeTts(shouldFail: true);
    final ticker = _FakeTicker();

    when(() => mockRoutine.watchById('r_sides'))
        .thenAnswer((_) => Stream.value(makeTwoStepDetail()));
    when(
      () => mockSession.startSession(
        routineId: any(named: 'routineId'),
        bodyArea: any(named: 'bodyArea'),
        painBefore: any(named: 'painBefore'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRoutine),
        sessionRepositoryProvider.overrideWithValue(mockSession),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        sessionTickerFactoryProvider.overrideWithValue(() => ticker),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
        ttsServiceProvider.overrideWithValue(failingTts),
      ],
    );
    addTearDown(container.dispose);

    await container.read(voiceGuidanceEnabledProvider.notifier).setEnabled(true);
    await container.read(sessionControllerProvider('r_sides').future);
    await container
        .read(sessionControllerProvider('r_sides').notifier)
        .begin(4);

    final uiState =
        container.read(sessionControllerProvider('r_sides')).asData!.value;
    expect(uiState.voiceUnavailableHint, isTrue);
    expect(uiState.machine.phase, SessionPhase.running);
  });

  test('SessionLogRemoteSource round-trips skippedIds and tolerates missing field',
      () {
    final log = SessionLog(
      id: 's1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'pending',
      syncAttempts: 0,
      lastError: null,
      routineId: 'r1',
      bodyArea: 'neck',
      startedAt: now,
      completedAt: now,
      painBefore: 6,
      painAfter: 4,
      exercisesCompleted: 2,
      exercisesTotal: 3,
      skippedJson: jsonEncode(['neck_side_tilt']),
    );

    final map = SessionLogRemoteSource.toRemote(log);
    expect(map['skippedIds'], ['neck_side_tilt']);

    final decoded = SessionLogRemoteSource.fromRemote('s1', map);
    expect(decoded.skippedJson, jsonEncode(['neck_side_tilt']));

    // Old document without skippedIds field decodes cleanly.
    final legacyMap = Map<String, dynamic>.from(map)..remove('skippedIds');
    final legacyDecoded = SessionLogRemoteSource.fromRemote('s1', legacyMap);
    expect(legacyDecoded.skippedJson, isNull);
  });

  test('AppDatabase migrates v2 -> v3 preserving existing rows', () async {
    final executor = NativeDatabase.memory(
      setup: (rawDb) {
        rawDb.execute('''
          CREATE TABLE exercises_table (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL,
            body_area TEXT NOT NULL,
            instructions TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL,
            difficulty TEXT NOT NULL,
            illustration_key TEXT NOT NULL,
            safety_note TEXT NOT NULL,
            content_version INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          CREATE TABLE session_logs (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            routine_id TEXT,
            body_area TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            completed_at INTEGER,
            pain_before INTEGER NOT NULL,
            pain_after INTEGER,
            exercises_completed INTEGER NOT NULL,
            exercises_total INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          INSERT INTO exercises_table (
            id, name, body_area, instructions, duration_seconds,
            difficulty, illustration_key, safety_note, content_version
          ) VALUES (
            'ex_v2', 'Old Stretch', 'neck', 'Move slowly', 30,
            'gentle', 'neck_chin_tuck', 'Stop if sharp', 1
          );
        ''');
        rawDb.execute('''
          INSERT INTO session_logs (
            id, user_id, created_at, updated_at, body_area,
            started_at, pain_before, exercises_completed, exercises_total
          ) VALUES (
            'log_v2', 'u1', 1700000000, 1700000000, 'neck',
            1700000000, 5, 2, 2
          );
        ''');
        rawDb.execute('PRAGMA user_version = 2;');
      },
    );

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final ex = await db.exerciseDao.getById('ex_v2');
    expect(ex, isNotNull);
    expect(ex!.sidesMode, 'both');

    final logs = await db.sessionDao.watchAll('u1').first;
    expect(logs.length, 1);
    expect(logs.first.id, 'log_v2');
    expect(logs.first.skippedJson, isNull);
  });

  test('SeedService contentVersion bump updates exercises without duplicating',
      () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);

    final v1Bundle = _FakeAssetBundle({
      'assets/data/exercises.json': jsonEncode([
        {
          'id': 'neck_side_tilt',
          'name': 'Gentle Side Neck Tilt',
          'bodyArea': 'neck',
          'instructions': ['Tilt gently.'],
          'durationSeconds': 40,
          'difficulty': 'beginner',
          'illustrationKey': 'neck_side_tilt',
          'safetyNote': 'Stop if sharp.',
        },
      ]),
      'assets/data/routines.json': jsonEncode([]),
    });

    final v1Res = await SeedService(db, bundle: v1Bundle, contentVersion: 1).seed();
    expect(v1Res.isSuccess, isTrue);
    expect((await db.exerciseDao.getById('neck_side_tilt'))!.sidesMode, 'both');

    final v2Bundle = _FakeAssetBundle({
      'assets/data/exercises.json': jsonEncode([
        {
          'id': 'neck_side_tilt',
          'name': 'Gentle Side Neck Tilt',
          'bodyArea': 'neck',
          'instructions': ['Tilt gently.'],
          'durationSeconds': 40,
          'difficulty': 'beginner',
          'illustrationKey': 'neck_side_tilt',
          'safetyNote': 'Stop if sharp.',
          'sidesMode': 'oneSideTwice',
        },
      ]),
      'assets/data/routines.json': jsonEncode([]),
    });

    final v2Res = await SeedService(db, bundle: v2Bundle, contentVersion: 2).seed();
    expect(v2Res.isSuccess, isTrue);
    final all = await db.exerciseDao.watchAll().first;
    expect(all.length, 1);
    expect(all.first.sidesMode, 'oneSideTwice');
    expect(all.first.contentVersion, 2);
  });

  testWidgets(
      'SessionScreen renders Voice guidance switch, Left/Right side label, Too painful? Skip, Add 1 minute, and fits 360x640 at 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final ticker = _FakeTicker();
    final tts = _FakeTts();

    when(() => mockRoutine.watchById('r_sides'))
        .thenAnswer((_) => Stream.value(makeTwoStepDetail()));
    when(
      () => mockSession.startSession(
        routineId: any(named: 'routineId'),
        bodyArea: any(named: 'bodyArea'),
        painBefore: any(named: 'painBefore'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));
    when(
      () => mockSession.extendSession(
        sessionId: 's1',
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog(total: 6)));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRoutine),
          sessionRepositoryProvider.overrideWithValue(mockSession),
          latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
          sessionTickerFactoryProvider.overrideWithValue(() => ticker),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          ttsServiceProvider.overrideWithValue(tts),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const SessionScreen(sessionId: 'r_sides'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Voice guidance'), findsOneWidget);
    await tester.ensureVisible(find.text('Begin'));
    await tester.tap(find.text('Begin'));
    await tester.pumpAndSettle();

    expect(find.text('Left side'), findsOneWidget);
    expect(find.text('Too painful? Skip'), findsOneWidget);

    await tester.ensureVisible(find.text('Too painful? Skip'));
    await tester.tap(find.text('Too painful? Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Right side'), findsOneWidget);

    // Finish remaining steps to completion.
    ticker.fire(const Duration(seconds: 15)); // Rest
    await tester.pumpAndSettle();
    ticker.fire(const Duration(seconds: 3)); // Chin Tuck
    await tester.pumpAndSettle();
    ticker.fire(const Duration(seconds: 20)); // Completed
    await tester.pumpAndSettle();

    expect(find.text('1 exercise skipped for comfort'), findsOneWidget);
    expect(find.text('Add 1 minute'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
