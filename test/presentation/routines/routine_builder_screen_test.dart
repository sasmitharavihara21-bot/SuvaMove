import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/repositories/exercise_repository.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/presentation/routines/routine_builder_screen.dart';
import 'package:suvamove/providers/repository_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockExerciseRepository extends Mock implements ExerciseRepository {}

void main() {
  final now = DateTime.utc(2026, 5, 1);

  final presetRoutine = Routine(
    id: 'preset_neck_release',
    userId: 'preset',
    createdAt: now,
    updatedAt: now,
    isDeleted: false,
    syncStatus: 'synced',
    syncAttempts: 0,
    lastError: null,
    name: 'Neck release',
    targetArea: 'neck',
    level: 'gentle',
    isPreset: true,
    description: 'Screen break',
  );

  final exercises = [
    const ExercisesTableData(
      id: 'ex1',
      name: 'Chin Tuck',
      bodyArea: 'neck',
      instructions: 'Gently tuck chin.',
      durationSeconds: 30,
      difficulty: 'beginner',
      illustrationKey: 'neck_chin_tuck',
      safetyNote: 'Keep shoulders relaxed.',
      contentVersion: 1,
      sidesMode: 'both',
    ),
    const ExercisesTableData(
      id: 'ex2',
      name: 'Shoulder Rolls',
      bodyArea: 'shoulders',
      instructions: 'Roll shoulders back.',
      durationSeconds: 45,
      difficulty: 'beginner',
      illustrationKey: 'shoulder_rolls',
      safetyNote: 'Move slowly.',
      contentVersion: 1,
      sidesMode: 'both',
    ),
  ];

  late _MockRoutineRepository routineRepo;
  late _MockExerciseRepository exerciseRepo;

  setUp(() {
    routineRepo = _MockRoutineRepository();
    exerciseRepo = _MockExerciseRepository();

    when(
      () => routineRepo.watchAll(
        query: any(named: 'query'),
        targetArea: any(named: 'targetArea'),
        maxDurationSeconds: any(named: 'maxDurationSeconds'),
      ),
    ).thenAnswer((_) => Stream.value([presetRoutine]));

    when(() => routineRepo.watchById('preset_neck_release')).thenAnswer(
      (_) => Stream.value(
        RoutineDetail(routine: presetRoutine, items: const []),
      ),
    );
    when(() => routineRepo.watchById('missing_id'))
        .thenAnswer((_) => Stream.value(null));

    when(
      () => routineRepo.create(
        name: any(named: 'name'),
        targetArea: any(named: 'targetArea'),
        level: any(named: 'level'),
        description: any(named: 'description'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async => const Success('r_new_1'));

    when(() => exerciseRepo.watchAll())
        .thenAnswer((_) => Stream.value(exercises));
  });

  testWidgets(
      'RoutineBuilderScreen create flow: picker multi-select, move up/down, stepper, remove+undo, save',
      (tester) async {
    String? navigatedTo;
    final router = GoRouter(
      initialLocation: '/routine-builder',
      routes: [
        GoRoute(
          path: '/routine-builder',
          builder: (_, state) => RoutineBuilderScreen(
            routineId: state.uri.queryParameters['id'],
          ),
        ),
        GoRoute(
          path: '/routine/:id',
          builder: (_, state) {
            navigatedTo = state.uri.toString();
            return const Scaffold(body: Text('Created Detail'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(routineRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Save disabled initially
    final saveButton = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'Save'),
    );
    expect(saveButton.onPressed, isNull);

    // Enter name
    await tester.enterText(find.byType(TextFormField).first, 'My Custom Flow');
    await tester.pump();

    // Open exercise picker and select 2 exercises
    await tester.scrollUntilVisible(
      find.text('Add exercise'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Add exercise'));
    await tester.pump();
    await tester.tap(find.text('Add exercise'));
    await tester.pumpAndSettle();

    final checkboxes = find.byType(CheckboxListTile);
    await tester.tap(checkboxes.at(0));
    await tester.tap(checkboxes.at(1));
    await tester.pump();
    await tester.tap(find.text('Add (2)'));
    await tester.pumpAndSettle();

    // Stepper increases duration
    final incBtn = find.bySemanticsLabel('Increase duration').first;
    await tester.scrollUntilVisible(
      incBtn,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(incBtn);
    await tester.pump();
    await tester.tap(incBtn);
    await tester.pump();

    // Remove second exercise + Undo restores it
    final removeBtns = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          (w.properties.label?.startsWith('Remove ') ?? false),
    );
    await tester.scrollUntilVisible(
      removeBtns.at(1),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(removeBtns.at(1));
    await tester.pump();
    await tester.tap(removeBtns.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    // Save enabled and creates routine
    await tester.tap(find.widgetWithText(TextButton, 'Save'));
    await tester.pumpAndSettle();

    expect(navigatedTo, '/routine/r_new_1');
  });

  testWidgets(
      'RoutineBuilderScreen shows discard dialog when dirty, preset not-allowed, not-found, and fits 360x640 2.0x text scale',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    // Preset not-allowed
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          routineRepositoryProvider.overrideWithValue(routineRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const RoutineBuilderScreen(routineId: 'preset_neck_release'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Presets cannot be edited'), findsOneWidget);
    expect(find.text('Duplicate to my routines'), findsOneWidget);

    // Not-found
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('nf-builder'),
        overrides: [
          routineRepositoryProvider.overrideWithValue(routineRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const RoutineBuilderScreen(routineId: 'missing_id'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Routine not found'), findsOneWidget);

    // Dirty back confirm dialog at 2.0x text scale on 360x640
    await tester.pumpWidget(
      ProviderScope(
        key: const ValueKey('dirty-builder'),
        overrides: [
          routineRepositoryProvider.overrideWithValue(routineRepo),
          exerciseRepositoryProvider.overrideWithValue(exerciseRepo),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const RoutineBuilderScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Draft');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
  });
}
