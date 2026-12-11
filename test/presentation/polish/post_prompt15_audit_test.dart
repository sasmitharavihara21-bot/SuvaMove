import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/core/widgets/suva_pain_calendar.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/session_repository.dart';
import 'package:suvamove/domain/services/insights_e7_service.dart';
import 'package:suvamove/domain/services/session_machine.dart';
import 'package:suvamove/presentation/session/session_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockSessionRepository extends Mock implements SessionRepository {}

class _MockPainRepository extends Mock implements PainRepository {}

class _MockExerciseRepository extends Mock implements ExerciseRepository {}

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
  @override
  Future<void> exerciseChanged() async {}

  @override
  Future<void> sessionCompleted() async {}
}

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  final now = DateTime.utc(2026, 6, 10, 12, 0);

  RoutineDetail makeDetail() {
    return RoutineDetail(
      routine: Routine(
        id: 'r1',
        userId: 'preset',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: 'Neck Flow',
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
            routineId: 'r1',
            exerciseId: 'neck_chin_tuck',
            position: 0,
            durationSeconds: 10,
          ),
          exercise: const ExercisesTableData(
            id: 'neck_chin_tuck',
            name: 'Chin tuck',
            bodyArea: 'neck',
            instructions: 'Tuck gently.',
            durationSeconds: 10,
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

  SessionLog makeLog() => SessionLog(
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
        exercisesCompleted: 1,
        exercisesTotal: 1,
        skippedJson: null,
      );

  test('Post-session PainEntry is created at most once per completed session',
      () async {
    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final mockPain = _MockPainRepository();
    final ticker = _FakeTicker();

    when(() => mockRoutine.watchById('r1'))
        .thenAnswer((_) => Stream.value(makeDetail()));
    when(
      () => mockSession.startSession(
        routineId: any(named: 'routineId'),
        bodyArea: any(named: 'bodyArea'),
        painBefore: any(named: 'painBefore'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));
    when(
      () => mockSession.completeSession(
        sessionId: any(named: 'sessionId'),
        painAfter: any(named: 'painAfter'),
        exercisesCompleted: any(named: 'exercisesCompleted'),
        exercisesTotal: any(named: 'exercisesTotal'),
        skippedExerciseIds: any(named: 'skippedExerciseIds'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));
    when(
      () => mockSession.extendSession(
        sessionId: any(named: 'sessionId'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));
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
    ).thenAnswer((_) async => const Success('p_new'));

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRoutine),
        sessionRepositoryProvider.overrideWithValue(mockSession),
        painRepositoryProvider.overrideWithValue(mockPain),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        sessionTickerFactoryProvider.overrideWithValue(() => ticker),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
        ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider('r1').future);
    final controller = container.read(sessionControllerProvider('r1').notifier);
    await controller.begin(6);
    ticker.fire(const Duration(seconds: 10));

    // Double-tap submitRating -> only 1 PainEntry created.
    await Future.wait([
      controller.submitRating(painAfter: 4),
      controller.submitRating(painAfter: 4),
    ]);

    // Extend by 1 minute (6 x 10s steps with 3s rest gaps) and complete again -> still only 1 PainEntry created.
    await controller.addOneMinute();
    for (var i = 0; i < 6; i++) {
      ticker.fire(const Duration(seconds: 10));
      if (i < 5) {
        ticker.fire(const Duration(seconds: 3));
      }
    }
    expect(
      container.read(sessionControllerProvider('r1')).asData!.value.machine.phase,
      SessionPhase.completed,
    );
    await controller.submitRating(painAfter: 3);

    verify(
      () => mockPain.create(
        bodyArea: 'neck',
        side: 'both',
        painLevel: any(named: 'painLevel'),
        painType: 'stiff',
        note: any(named: 'note'),
        triggers: any(named: 'triggers'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).called(1);
  });

  test('Cancelled session never creates a post-session PainEntry', () async {
    final mockRoutine = _MockRoutineRepository();
    final mockSession = _MockSessionRepository();
    final mockPain = _MockPainRepository();
    final ticker = _FakeTicker();

    when(() => mockRoutine.watchById('r1'))
        .thenAnswer((_) => Stream.value(makeDetail()));
    when(
      () => mockSession.startSession(
        routineId: any(named: 'routineId'),
        bodyArea: any(named: 'bodyArea'),
        painBefore: any(named: 'painBefore'),
        exercisesTotal: any(named: 'exercisesTotal'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));
    when(
      () => mockSession.cancelSession(
        sessionId: any(named: 'sessionId'),
        exercisesCompleted: any(named: 'exercisesCompleted'),
      ),
    ).thenAnswer((_) async => Success(makeLog()));

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRoutine),
        sessionRepositoryProvider.overrideWithValue(mockSession),
        painRepositoryProvider.overrideWithValue(mockPain),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        sessionTickerFactoryProvider.overrideWithValue(() => ticker),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
        ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
      ],
    );
    addTearDown(container.dispose);

    await container.read(sessionControllerProvider('r1').future);
    final controller = container.read(sessionControllerProvider('r1').notifier);
    await controller.begin(6);
    await controller.requestEndEarly();
    expect(
      container.read(sessionControllerProvider('r1')).asData!.value.machine.phase,
      SessionPhase.cancelled,
    );
    await controller.submitRating(painAfter: 5);

    verifyNever(
      () => mockPain.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        triggers: any(named: 'triggers'),
        loggedAt: any(named: 'loggedAt'),
      ),
    );
  });

  test('SuvaPainCalendar foreground/background pairs meet 4.5:1 contrast in light and dark themes',
      () {
    for (final scale in [PainScaleColors.light, PainScaleColors.dark]) {
      for (final bg in [scale.mild, scale.moderate, scale.strong]) {
        final fg = bg.computeLuminance() > 0.179
            ? const Color(0xFF111827)
            : Colors.white;
        expect(_contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets(
      'SuvaPainCalendar respects reduced motion and Quick Reset Focus area fits 360x640 2.0x',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    const e7 = InsightsE7Service();
    final grid = e7.buildMonthGrid(
      year: 2026,
      month: 6,
      entries: [
        CalendarPainInput(
          id: 'p1',
          bodyArea: 'neck',
          painLevel: 5,
          painType: 'tight',
          triggers: const [],
          loggedAt: now,
        ),
      ],
      sessions: const [],
    );

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          theme: SuvaTheme.dark(),
          home: Scaffold(
            body: SingleChildScrollView(
              child: SuvaPainCalendar(
                grid: grid,
                now: now,
                onPreviousMonth: () {},
                onNextMonth: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final containers = tester.widgetList<AnimatedContainer>(
      find.byType(AnimatedContainer),
    );
    for (final c in containers) {
      expect(c.duration, Duration.zero);
    }
    expect(tester.takeException(), isNull);

    // Quick Reset Focus area chips at 360x640 2.0x
    final mockEx = _MockExerciseRepository();
    when(() => mockEx.watchAll()).thenAnswer(
      (_) => Stream.value(const [
        ExercisesTableData(
          id: 'neck_chin_tuck',
          name: 'Chin tuck',
          bodyArea: 'neck',
          instructions: 'Tuck chin.',
          durationSeconds: 30,
          difficulty: 'gentle',
          illustrationKey: 'neck_chin_tuck',
          safetyNote: 'Stop if sharp.',
          contentVersion: 2,
          sidesMode: 'both',
        ),
      ]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          exerciseRepositoryProvider.overrideWithValue(mockEx),
          latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
          profileProvider.overrideWithValue(const AsyncData(null)),
          sessionTickerFactoryProvider.overrideWithValue(() => _FakeTicker()),
          wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
          hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
          ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const SessionScreen(sessionId: 'quick-reset'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Focus area'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
