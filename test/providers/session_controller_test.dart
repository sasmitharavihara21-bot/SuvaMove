import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _MockPainRepository extends Mock implements PainRepository {}

class _FakeTicker implements SessionTicker {
  void Function(Duration elapsed)? _onTick;
  bool isRunning = false;
  bool disposed = false;

  @override
  void start(void Function(Duration elapsed) onTick) {
    _onTick = onTick;
    isRunning = true;
  }

  void fire(Duration elapsed) {
    if (isRunning) _onTick?.call(elapsed);
  }

  @override
  void stop() {
    isRunning = false;
  }

  @override
  void dispose() {
    disposed = true;
    stop();
  }
}

class _FakeWakelock implements WakelockService {
  int enableCount = 0;
  int disableCount = 0;

  @override
  Future<void> enable() async => enableCount++;

  @override
  Future<void> disable() async => disableCount++;
}

class _FakeHaptics implements HapticsService {
  int changedCount = 0;
  int completedCount = 0;

  @override
  Future<void> exerciseChanged() async => changedCount++;

  @override
  Future<void> sessionCompleted() async => completedCount++;
}

void main() {
  final now = DateTime.utc(2026, 5, 1);

  final detail = RoutineDetail(
    routine: Routine(
      id: 'r1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      name: 'Neck Flow',
      targetArea: 'neck',
      level: 'gentle',
      isPreset: false,
      description: null,
    ),
    items: [
      RoutineItemWithExercise(
        item: RoutineItem(
          id: 'ri1',
          userId: 'u1',
          createdAt: now,
          updatedAt: now,
          isDeleted: false,
          syncStatus: 'synced',
          syncAttempts: 0,
          lastError: null,
          routineId: 'r1',
          exerciseId: 'neck_1',
          position: 0,
          durationSeconds: 10,
        ),
        exercise: const ExercisesTableData(
          id: 'neck_1',
          name: 'Chin Tuck',
          bodyArea: 'neck',
          instructions: 'Tuck chin.',
          durationSeconds: 10,
          difficulty: 'gentle',
          illustrationKey: 'neck_1',
          safetyNote: 'Stop if sharp.',
          contentVersion: 1,
          sidesMode: 'both',
        ),
      ),
    ],
  );

  final sampleLog = SessionLog(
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
    completedAt: null,
    painBefore: 7,
    painAfter: null,
    exercisesCompleted: 0,
    exercisesTotal: 1,
    skippedJson: null,
  );

  test('SessionController manages lifecycle, wakelock, haptics, background pause, and save retry',
      () async {
    final mockRoutineRepo = _MockRoutineRepository();
    final mockSessionRepo = _MockSessionRepository();
    final mockPainRepo = _MockPainRepository();
    when(
      () => mockPainRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        triggers: any(named: 'triggers'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Success('p_after'));
    final ticker = _FakeTicker();
    final wakelock = _FakeWakelock();
    final haptics = _FakeHaptics();

    when(() => mockRoutineRepo.watchById('r1'))
        .thenAnswer((_) => Stream.value(detail));
    when(
      () => mockSessionRepo.startSession(
        routineId: 'r1',
        bodyArea: 'neck',
        painBefore: 7,
        exercisesTotal: 1,
      ),
    ).thenAnswer((_) async => Success(sampleLog));

    final neckPain = PainEntry(
      id: 'p1',
      userId: 'u1',
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'synced',
      syncAttempts: 0,
      lastError: null,
      bodyArea: 'neck',
      side: 'both',
      painLevel: 7,
      painType: 'stiff',
      note: null,
      loggedAt: now,
    );

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
        sessionRepositoryProvider.overrideWithValue(mockSessionRepo),
        painRepositoryProvider.overrideWithValue(mockPainRepo),
        sessionTickerFactoryProvider.overrideWithValue(() => ticker),
        wakelockServiceProvider.overrideWithValue(wakelock),
        hapticsServiceProvider.overrideWithValue(haptics),
        ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
        latestPainPerAreaProvider.overrideWith(
          (ref) => Stream.value({'neck': neckPain}),
        ),
      ],
    );
    addTearDown(container.dispose);

    container.listen(latestPainPerAreaProvider, (_, _) {});
    await container.read(latestPainPerAreaProvider.future);

    final sub = container.listen(sessionControllerProvider('r1'), (_, _) {});
    addTearDown(sub.close);
    final initial = await container.read(sessionControllerProvider('r1').future);

    expect(initial.machine.painBefore, 7);

    final controller = container.read(sessionControllerProvider('r1').notifier);
    await controller.begin(7);
    expect(wakelock.enableCount, 1);
    expect(ticker.isRunning, isTrue);

    // Backgrounding pauses automatically
    controller.onAppBackgrounded();
    expect(
      container.read(sessionControllerProvider('r1')).asData!.value.machine.phase,
      SessionPhase.paused,
    );

    controller.resume();
    ticker.fire(const Duration(seconds: 10));
    expect(
      container.read(sessionControllerProvider('r1')).asData!.value.machine.phase,
      SessionPhase.completed,
    );
    expect(wakelock.disableCount, 1);
    expect(haptics.completedCount, 1);

    // Save failure keeps summary and exposes AppFailure
    when(
      () => mockSessionRepo.completeSession(
        sessionId: 's1',
        painAfter: 4,
        exercisesCompleted: 1,
        exercisesTotal: any(named: 'exercisesTotal'),
        skippedExerciseIds: any(named: 'skippedExerciseIds'),
      ),
    ).thenAnswer((_) async => const Failure(ServerFailure(message: 'DB error')));

    await controller.submitRating(painAfter: 4);
    final failedState =
        container.read(sessionControllerProvider('r1')).asData!.value;
    expect(failedState.saveError, isA<ServerFailure>());
    expect(failedState.isSaved, isFalse);

    // Retry succeeds
    when(
      () => mockSessionRepo.completeSession(
        sessionId: 's1',
        painAfter: 4,
        exercisesCompleted: 1,
        exercisesTotal: any(named: 'exercisesTotal'),
        skippedExerciseIds: any(named: 'skippedExerciseIds'),
      ),
    ).thenAnswer(
      (_) async => Success(sampleLog.copyWith(painAfter: const Value(4))),
    );
    await controller.submitRating(painAfter: 4);
    expect(
      container.read(sessionControllerProvider('r1')).asData!.value.isSaved,
      isTrue,
    );
    verify(
      () => mockPainRepo.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: 4,
        painType: 'stiff',
        note: 'After Neck Flow',
        triggers: any(named: 'triggers'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).called(1);
  });
}
