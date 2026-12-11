import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/services/tts_service.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/domain/services/recommendation_service.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/session_providers.dart';
import 'package:suvamove/providers/voice_guidance_provider.dart';

class _MockExerciseRepository extends Mock implements ExerciseRepository {}

class _NoOpTicker implements SessionTicker {
  @override
  void start(void Function(Duration elapsed) onTick) {}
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
  final now = DateTime.utc(2026, 6, 10, 12, 0);

  test('RecommendationService.suggestForArea targets chosen area', () {
    const service = RecommendationService();
    final suggestion = service.suggestForArea('wrists');
    expect(suggestion.routineId, 'preset_wrist_care');
    expect(suggestion.reason, 'Chosen by you for wrists.');
  });

  test('homeSuggestionProvider auto-suggests highest pain and respects manual area override',
      () {
    final pain = PainEntry(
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
      painType: 'tight',
      note: null,
      triggersJson: null,
      loggedAt: now,
    );

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        latestPainPerAreaProvider.overrideWithValue(
          AsyncData({'neck': pain}),
        ),
        profileProvider.overrideWithValue(const AsyncData(null)),
        routineLibraryProvider.overrideWithValue(const AsyncLoading()),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(homeSuggestionProvider).routineId, 'preset_neck_release');

    container.read(selectedSuggestionAreaProvider.notifier).selectArea('wrists');
    expect(container.read(homeSuggestionProvider).routineId, 'preset_wrist_care');

    container.read(selectedSuggestionAreaProvider.notifier).selectArea(null);
    expect(container.read(homeSuggestionProvider).routineId, 'preset_neck_release');
  });

  test('SessionController.selectQuickResetArea switches focus area during preCheck',
      () async {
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
        ExercisesTableData(
          id: 'wrists_flexor_stretch',
          name: 'Wrist stretch',
          bodyArea: 'wrists',
          instructions: 'Stretch wrist.',
          durationSeconds: 30,
          difficulty: 'gentle',
          illustrationKey: 'wrists_flexor_stretch',
          safetyNote: 'Stop if sharp.',
          contentVersion: 2,
          sidesMode: 'both',
        ),
      ]),
    );

    final container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        exerciseRepositoryProvider.overrideWithValue(mockEx),
        latestPainPerAreaProvider.overrideWithValue(const AsyncData({})),
        profileProvider.overrideWithValue(const AsyncData(null)),
        sessionTickerFactoryProvider.overrideWithValue(() => _NoOpTicker()),
        wakelockServiceProvider.overrideWithValue(_FakeWakelock()),
        hapticsServiceProvider.overrideWithValue(_FakeHaptics()),
        ttsServiceProvider.overrideWithValue(const NoOpTtsService()),
      ],
    );
    addTearDown(container.dispose);

    final initial = await container.read(
      sessionControllerProvider('quick-reset').future,
    );
    expect(initial.isQuickReset, isTrue);
    expect(initial.machine.plan.bodyArea, 'neck');

    container
        .read(sessionControllerProvider('quick-reset').notifier)
        .selectQuickResetArea('wrists');

    final updated = container
        .read(sessionControllerProvider('quick-reset'))
        .asData!
        .value;
    expect(updated.machine.plan.bodyArea, 'wrists');
    expect(updated.machine.plan.steps.first.exerciseId, 'wrists_flexor_stretch');
  });
}
