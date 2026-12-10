import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/presentation/routines/routine_detail_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 1);

  RoutineDetail makeDetail({required bool isPreset}) {
    final rId = isPreset ? 'preset_neck' : 'user_r1';
    return RoutineDetail(
      routine: Routine(
        id: rId,
        userId: isPreset ? 'preset' : 'u1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'synced',
        syncAttempts: 0,
        lastError: null,
        name: isPreset ? 'Neck release' : 'My Neck Flow',
        targetArea: 'neck',
        level: 'gentle',
        isPreset: isPreset,
        description: 'Gentle neck stretch.',
      ),
      items: [
        RoutineItemWithExercise(
          item: RoutineItem(
            id: 'ri1',
            userId: isPreset ? 'preset' : 'u1',
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'synced',
            syncAttempts: 0,
            lastError: null,
            routineId: rId,
            exerciseId: 'neck_chin_tuck',
            position: 0,
            durationSeconds: 60,
          ),
          exercise: const ExercisesTableData(
            id: 'neck_chin_tuck',
            name: 'Seated Chin Tuck',
            bodyArea: 'neck',
            instructions: 'Glide chin gently back.',
            durationSeconds: 60,
            difficulty: 'gentle',
            illustrationKey: 'neck_chin_tuck',
            safetyNote: 'Stop if sharp pain occurs.',
            contentVersion: 1,
            sidesMode: 'both',
          ),
        ),
      ],
    );
  }

  testWidgets('Preset RoutineDetailScreen expands instructions, duplicates, and starts session',
      (tester) async {
    final mockRepo = _MockRoutineRepository();
    when(() => mockRepo.duplicatePreset('preset_neck'))
        .thenAnswer((_) async => const Success('copy-1'));

    String? launchedSession;
    final router = GoRouter(
      initialLocation: '/routine/preset_neck',
      routes: [
        GoRoute(
          path: '/routine/:id',
          builder: (_, state) =>
              RoutineDetailScreen(routineId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/session/:id',
          builder: (_, state) {
            launchedSession = state.uri.toString();
            return const Scaffold(body: Text('Session'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRepo),
          routineDetailProvider.overrideWith(
            (ref, id) => Stream.value(makeDetail(isPreset: true)),
          ),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1. Seated Chin Tuck'), findsOneWidget);
    expect(find.text('1 min'), findsNWidgets(2)); // header chip + step tile

    // Expand step to view instructions and safetyNote
    await tester.tap(find.text('1. Seated Chin Tuck'));
    await tester.pumpAndSettle();
    expect(find.text('Glide chin gently back.'), findsOneWidget);
    expect(find.text('Stop if sharp pain occurs.'), findsOneWidget);

    // Preset menu shows Duplicate only (never Edit or Delete)
    await tester.tap(find.byTooltip('Routine actions'));
    await tester.pumpAndSettle();
    expect(find.text('Duplicate to my routines'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);

    await tester.tap(find.text('Duplicate to my routines'));
    await tester.pumpAndSettle();
    expect(find.text('Added to My routines'), findsOneWidget);

    // Start session
    await tester.tap(find.text('Start session'));
    await tester.pumpAndSettle();
    expect(launchedSession, '/session/preset_neck');
  });

  testWidgets('User RoutineDetailScreen deletes with confirmation + Undo and handles not-found + 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final mockRepo = _MockRoutineRepository();
    when(() => mockRepo.softDelete('user_r1'))
        .thenAnswer((_) async => const Success(null));
    when(() => mockRepo.restore('user_r1'))
        .thenAnswer((_) async => const Success(null));

    final router = GoRouter(
      initialLocation: '/routines',
      routes: [
        GoRoute(
          path: '/routines',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => context.push('/routine/user_r1'),
                child: const Text('Go detail'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/routine/:id',
          builder: (_, state) =>
              RoutineDetailScreen(routineId: state.pathParameters['id']!),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(mockRepo),
          routineDetailProvider.overrideWith(
            (ref, id) => Stream.value(makeDetail(isPreset: false)),
          ),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Go detail'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Routine actions'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);

    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();

    verify(() => mockRepo.softDelete('user_r1')).called(1);
    expect(find.text('Routine deleted'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pump();
    verify(() => mockRepo.restore('user_r1')).called(1);

    // Not-found state
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('not-found-scope'),
        overrides: [
          routineDetailProvider.overrideWith((ref, id) => Stream.value(null)),
          favouritesProvider.overrideWith((ref, t) => Stream.value(const [])),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const RoutineDetailScreen(routineId: 'missing'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Routine not found'), findsOneWidget);
  });
}
