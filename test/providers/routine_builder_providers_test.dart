import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/providers/auth_provider.dart';
import 'package:suvamove/providers/database_provider.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_builder_providers.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const user = AuthUser(uid: 'u1', email: 'a@b.com', displayName: 'Alex');

  test('RoutineBuilderNotifier creates & edits atomically with in-memory Drift and tracks isDirty',
      () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final seedRes = await SeedService(db).seed();
    expect(seedRes.isSuccess, isTrue);

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        currentUserProvider.overrideWithValue(user),
        syncRequesterProvider.overrideWithValue(const NoOpSyncRequester()),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(routineBuilderProvider('new'), (_, _) {});
    addTearDown(sub.close);
    final initial = await container.read(routineBuilderProvider('new').future);
    expect(initial.isDirty, isFalse);
    expect(initial.isValid, isFalse);
    // Validation errors hidden until touched or submitted
    expect(initial.errorFor('name'), isNull);

    final notifier = container.read(routineBuilderProvider('new').notifier);
    notifier.setName('X');
    expect(
      container.read(routineBuilderProvider('new')).asData!.value.errorFor('name'),
      isNotNull,
    );

    notifier.setName('Desk Mini Flow');
    expect(
      container.read(routineBuilderProvider('new')).asData!.value.isDirty,
      isTrue,
    );

    final exercises = await db.exerciseDao.getAll();
    notifier.addExercises([exercises[0], exercises[1]]);

    final saveRes = await notifier.save();
    expect(saveRes, isA<Success<String>>());
    final savedId = saveRes.getOrNull()!;

    final detail = await container
        .read(routineRepositoryProvider)
        .watchById(savedId)
        .first;
    expect(detail, isNotNull);
    expect(detail!.routine.name, 'Desk Mini Flow');
    expect(detail.items.map((i) => i.item.position).toList(), [0, 1]);

    // Edit mode: keeping own name is allowed
    final editSub = container.listen(routineBuilderProvider(savedId), (_, _) {});
    addTearDown(editSub.close);
    final editState =
        await container.read(routineBuilderProvider(savedId).future);
    expect(editState.isDirty, isFalse);
    expect(editState.isValid, isTrue);

    final editNotifier =
        container.read(routineBuilderProvider(savedId).notifier);
    editNotifier.setDescription('Updated description');
    expect((await editNotifier.save()), isA<Success<String>>());

    // Preset id -> not allowed; unknown id -> not found
    final presetSub = container.listen(
      routineBuilderProvider('preset_neck_release'),
      (_, _) {},
    );
    addTearDown(presetSub.close);
    final presetState = await container
        .read(routineBuilderProvider('preset_neck_release').future);
    expect(presetState.isPresetNotAllowed, isTrue);

    final missingSub =
        container.listen(routineBuilderProvider('does_not_exist'), (_, _) {});
    addTearDown(missingSub.close);
    final missingState =
        await container.read(routineBuilderProvider('does_not_exist').future);
    expect(missingState.notFound, isTrue);
  });

  test('RoutineBuilderNotifier keeps draft on save failure', () async {
    final mockRepo = _MockRoutineRepository();
    when(() => mockRepo.watchAll()).thenAnswer((_) => Stream.value(const []));
    when(
      () => mockRepo.create(
        name: any(named: 'name'),
        targetArea: any(named: 'targetArea'),
        level: any(named: 'level'),
        description: any(named: 'description'),
        items: any(named: 'items'),
      ),
    ).thenAnswer(
      (_) async => const Failure(ServerFailure(message: 'Disk full')),
    );

    final container = ProviderContainer(
      overrides: [
        routineRepositoryProvider.overrideWithValue(mockRepo),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(routineBuilderProvider('new'), (_, _) {});
    addTearDown(sub.close);
    await container.read(routineBuilderProvider('new').future);

    final notifier = container.read(routineBuilderProvider('new').notifier);
    notifier.setName('Valid Routine');
    notifier.addExercises(const [
      ExercisesTableData(
        id: 'ex1',
        name: 'Chin Tuck',
        bodyArea: 'neck',
        instructions: 'Tuck',
        durationSeconds: 30,
        difficulty: 'gentle',
        illustrationKey: 'ex1',
        safetyNote: 'Stop if sharp.',
        contentVersion: 1,
        sidesMode: 'both',
      ),
    ]);

    final res = await notifier.save();
    expect(res, isA<Failure<String>>());
    final state = container.read(routineBuilderProvider('new')).asData!.value;
    expect(state.saveStatus, RoutineBuilderSaveStatus.failure);
    expect(state.saveError?.message, 'Disk full');
    expect(state.draft.name, 'Valid Routine');
  });
}
