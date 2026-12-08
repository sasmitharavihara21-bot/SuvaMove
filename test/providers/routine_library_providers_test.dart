import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 1);

  RoutineSummary makeSummary({
    required String id,
    required String name,
    required String area,
    required String level,
    required int durationSeconds,
    bool isPreset = true,
    String? description,
  }) {
    return RoutineSummary(
      routine: Routine(
        id: id,
        userId: isPreset ? 'preset' : 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: name,
        targetArea: area,
        level: level,
        isPreset: isPreset,
        description: description,
      ),
      exerciseCount: 3,
      totalDurationSeconds: durationSeconds,
      firstIllustrationKey: 'neck_chin_tuck',
    );
  }

  final sample = [
    makeSummary(
      id: 'p_short',
      name: 'Wrist Care',
      area: 'wrists',
      level: 'beginner',
      durationSeconds: 299,
      description: 'Typing comfort',
    ),
    makeSummary(
      id: 'p_5min',
      name: 'Neck Release',
      area: 'neck',
      level: 'gentle',
      durationSeconds: 300,
      description: 'Screen stiffness',
    ),
    makeSummary(
      id: 'p_10min',
      name: 'Back Flow',
      area: 'lowerBack',
      level: 'moderate',
      durationSeconds: 600,
      description: 'Posture reset',
    ),
    makeSummary(
      id: 'p_long',
      name: 'Full Leg Reset',
      area: 'legs',
      level: 'moderate',
      durationSeconds: 601,
    ),
    makeSummary(
      id: 'u_custom',
      name: 'My Morning Neck',
      area: 'neck',
      level: 'gentle',
      durationSeconds: 300,
      isPreset: false,
    ),
  ];

  group('filterRoutines', () {
    test('filters by tab, search (name/area/description), area, duration boundaries, level, and favourites',
        () {
      // Presets tab only
      expect(
        filterRoutines(sample, const RoutineLibraryFilterState(), const {})
            .map((e) => e.routine.id),
        ['p_short', 'p_5min', 'p_10min', 'p_long'],
      );

      // My routines tab
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(tab: RoutineLibraryTab.myRoutines),
          const {},
        ).map((e) => e.routine.id),
        ['u_custom'],
      );

      // Search by description
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(searchQuery: 'typing'),
          const {},
        ).map((e) => e.routine.id),
        ['p_short'],
      );

      // Duration boundaries: < 300, 300..600 inclusive, > 600
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(
            durationBucket: RoutineDurationBucket.under5Min,
          ),
          const {},
        ).map((e) => e.routine.id),
        ['p_short'],
      );
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(
            durationBucket: RoutineDurationBucket.fiveTo10Min,
          ),
          const {},
        ).map((e) => e.routine.id),
        ['p_5min', 'p_10min'],
      );
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(
            durationBucket: RoutineDurationBucket.over10Min,
          ),
          const {},
        ).map((e) => e.routine.id),
        ['p_long'],
      );

      // Combined: area + level + favouritesOnly
      expect(
        filterRoutines(
          sample,
          const RoutineLibraryFilterState(
            targetArea: 'neck',
            level: 'gentle',
            favouritesOnly: true,
          ),
          {'p_5min'},
        ).map((e) => e.routine.id),
        ['p_5min'],
      );
    });
  });

  group('RoutineCommandNotifier', () {
    test('handles success and failure paths without throwing', () async {
      final mockRepo = _MockRoutineRepository();
      when(() => mockRepo.duplicatePreset('p1'))
          .thenAnswer((_) async => const Success('copy-1'));
      when(() => mockRepo.softDelete('copy-1'))
          .thenAnswer((_) async => const Failure(ValidationFailure(fieldErrors: {}, message: 'Cannot delete')));
      when(() => mockRepo.restore('copy-1'))
          .thenAnswer((_) async => const Success(null));

      final container = ProviderContainer(
        overrides: [routineRepositoryProvider.overrideWithValue(mockRepo)],
      );
      addTearDown(container.dispose);

      final notifier = container.read(routineCommandProvider.notifier);
      expect(await notifier.duplicatePreset('p1'), const Success<String>('copy-1'));
      expect(container.read(routineCommandProvider).hasError, isFalse);

      final fail = await notifier.deleteRoutine('copy-1');
      expect(fail, isA<Failure<void>>());
      expect(container.read(routineCommandProvider).hasError, isTrue);

      expect(await notifier.restoreRoutine('copy-1'), const Success<void>(null));
      expect(container.read(routineCommandProvider).hasError, isFalse);
    });
  });
}
