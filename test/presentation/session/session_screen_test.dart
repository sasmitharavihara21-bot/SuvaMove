import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/presentation/session/session_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockExerciseRepository extends Mock implements ExerciseRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _MockPainRepository extends Mock implements PainRepository {}

class _FakeTicker implements SessionTicker {
  void Function(Duration elapsed)? _onTick;

  @override
  void start(void Function(Duration elapsed) onTick) => _onTick = onTick;

  void fire(Duration elapsed) => _onTick?.call(elapsed);

  @override
  void stop() {}

  @override
  void dispose() {}
}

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

void main() {
  final now = DateTime.utc(2026, 5, 1);

  final sampleDetail = RoutineDetail(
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
    painBefore: 5,
    painAfter: null,
    exercisesCompleted: 0,
    exercisesTotal: 1,
    skippedJson: null,
  );

  testWidgets('SessionScreen pre-check -> running -> pause -> completion -> worsening advisory at 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final mockPain = _MockPainRepository();
    when(
      () => mockPain.create(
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

    when(() => mockRoutine.watchById('r1'))
        .thenAnswer((_) => Stream.value(sampleDetail));
    when(
      () => mockSession.startSession(
        routineId: 'r1',
        bodyArea: 'neck',
        painBefore: any(named: 'painBefore'),
        exercisesTotal: 1,
      ),
    ).thenAnswer((_) async => Success(sampleLog));
    when(
      () => mockSession.completeSession(
        sessionId: 's1',
        painAfter: any(named: 'painAfter'),
        exercisesCompleted: 1,
        exercisesTotal: any(named: 'exercisesTotal'),
        skippedExerciseIds: any(named: 'skippedExerciseIds'),
      ),
    ).thenAnswer((_) async => Success(sampleLog));

    final router = GoRouter(
      initialLocation: '/session/r1',
      routes: [
        GoRoute(
          path: '/session/:id',
          builder: (_, state) =>
              SessionScreen(sessionId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/body',
          builder: (_, _) => const Scaffold(body: Text('Body Home')),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRoutine),
          sessionRepositoryProvider.overrideWithValue(mockSession),
          painRepositoryProvider.overrideWithValue(mockPain),
          sessionTickerFactoryProvider.overrideWithValue(() => ticker),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Neck Flow'), findsOneWidget);

    // Raise pain to 8 -> shows high-pain advisory
    final incFinder = find.bySemanticsLabel('Increase pain level');
    await tester.ensureVisible(incFinder);
    for (var i = 0; i < 3; i++) {
      await tester.tap(incFinder);
      await tester.pump();
    }
    expect(find.text('Continue gently'), findsOneWidget);

    await tester.ensureVisible(find.text('Continue gently'));
    await tester.tap(find.text('Continue gently'));
    await tester.pumpAndSettle();

    // Running state -> Pause
    expect(find.text('Exercise 1 of 1'), findsOneWidget);
    await tester.ensureVisible(find.bySemanticsLabel('Pause'));
    await tester.tap(find.bySemanticsLabel('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);

    // Close button shows confirm dialog
    await tester.ensureVisible(find.bySemanticsLabel('Close session'));
    await tester.tap(find.bySemanticsLabel('Close session'));
    await tester.pumpAndSettle();
    expect(find.text('End session?'), findsOneWidget);
    await tester.tap(find.text('Keep going'));
    await tester.pumpAndSettle();

    // Resume and complete via ticker
    await tester.ensureVisible(find.bySemanticsLabel('Resume').first);
    await tester.tap(find.bySemanticsLabel('Resume').first);
    await tester.pump();
    ticker.fire(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    expect(find.text('Nice work'), findsOneWidget);

    // Increase painAfter to 10 (>= 8 + 2) -> worsening advisory after Done
    final incAfterFinder = find.bySemanticsLabel('Increase pain level');
    await tester.ensureVisible(incAfterFinder);
    for (var i = 0; i < 2; i++) {
      await tester.tap(incAfterFinder);
      await tester.pump();
    }
    await tester.ensureVisible(find.text('Done'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('Pain 8 → 10'), findsOneWidget);
    expect(
      find.textContaining('consider seeing a doctor'),
      findsOneWidget,
    );
  });

  testWidgets('SessionScreen handles not-found state and quick-reset plan',
      (tester) async {
    final mockRoutine = _MockRoutineRepository();
    final mockExercise = _MockExerciseRepository();

    when(() => mockRoutine.watchById('missing'))
        .thenAnswer((_) => Stream.value(null));
    when(() => mockExercise.watchAll()).thenAnswer(
      (_) => Stream.value(
        List.generate(
          6,
          (i) => ExercisesTableData(
            id: 'neck_$i',
            name: 'Neck $i',
            bodyArea: 'neck',
            instructions: 'Move gently.',
            durationSeconds: 30,
            difficulty: 'gentle',
            illustrationKey: 'neck_$i',
            safetyNote: 'Stop if sharp.',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRoutine),
          exerciseRepositoryProvider.overrideWithValue(mockExercise),
          sessionTickerFactoryProvider.overrideWithValue(_FakeTicker.new),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
          profileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const SessionScreen(sessionId: 'missing'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Routine not found'), findsOneWidget);

    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('quick-reset-scope'),
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRoutine),
          exerciseRepositoryProvider.overrideWithValue(mockExercise),
          sessionTickerFactoryProvider.overrideWithValue(_FakeTicker.new),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          latestPainPerAreaProvider.overrideWith((ref) => Stream.value(const {})),
          profileProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const SessionScreen(sessionId: 'quick-reset'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Quick Reset · Neck'), findsOneWidget);
    expect(find.text('6 exercises · 3 min'), findsOneWidget);
  });
}
