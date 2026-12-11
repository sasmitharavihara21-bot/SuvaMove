import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/remote/sources/session_log_remote_source.dart';
import 'package:suvamove/data/repositories/routine_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:uuid/uuid.dart';

class _MockFirestoreRestClient extends Mock implements FirestoreRestClient {}

extension _ResultTestX<T> on Result<T> {
  T? get valueOrNull => getOrNull();
  AppFailure? get failureOrNull => switch (this) {
        Success<T>() => null,
        Failure<T>(:final failure) => failure,
      };
}

void main() {
  group('RoutineRepository coverage', () {
    late AppDatabase db;
    late RoutineRepository repo;
    String? currentUid;
    var now = DateTime.utc(2026, 4, 2, 10);

    setUp(() async {
      db = AppDatabase.inMemory();
      currentUid = 'user-1';
      now = DateTime.utc(2026, 4, 2, 10);
      repo = RoutineRepository(
        db: db,
        getCurrentUserId: () => currentUid,
        uuid: const Uuid(),
        clock: () => now,
        syncRequester: const NoOpSyncRequester(),
      );

      // Seed an exercise and a preset routine.
      await db.into(db.exercisesTable).insert(
            ExercisesTableCompanion.insert(
              id: 'ex_neck_1',
              name: 'Neck Tilt',
              bodyArea: 'neck',
              instructions: 'Tilt gently',
              durationSeconds: 30,
              difficulty: 'gentle',
              illustrationKey: 'neck_tilt',
              safetyNote: 'Stop if sharp pain',
              contentVersion: 1,
            ),
          );
      await db.into(db.routines).insert(
            RoutinesCompanion.insert(
              id: 'preset_neck',
              userId: SeedService.presetUserId,
              createdAt: now,
              updatedAt: now,
              name: 'Neck Preset Flow With A Very Long Title',
              targetArea: 'neck',
              level: 'gentle',
              isPreset: const Value(true),
            ),
          );
      await db.into(db.routineItems).insert(
            RoutineItemsCompanion.insert(
              id: 'preset_item_1',
              userId: SeedService.presetUserId,
              createdAt: now,
              updatedAt: now,
              routineId: 'preset_neck',
              exerciseId: 'ex_neck_1',
              position: 0,
              durationSeconds: 30,
            ),
          );
    });

    tearDown(() async {
      await db.close();
    });

    test('watchAll filters, watchAllWithStats, and watchById', () async {
      final filtered = await repo
          .watchAll(
            query: 'neck',
            targetArea: 'neck',
            maxDurationSeconds: 60,
          )
          .first;
      expect(filtered.map((r) => r.id), ['preset_neck']);

      final excludedByDuration =
          await repo.watchAll(maxDurationSeconds: 10).first;
      expect(excludedByDuration, isEmpty);

      final stats = await repo.watchAllWithStats().first;
      expect(stats.single.exerciseCount, 1);
      expect(stats.single.totalDurationSeconds, 30);
      expect(stats.single.firstIllustrationKey, 'neck_tilt');

      final detail = await repo.watchById('preset_neck').first;
      expect(detail?.items.single.exercise?.name, 'Neck Tilt');
      expect(detail?.totalDurationSeconds, 30);

      // Unauthenticated still sees presets.
      currentUid = null;
      expect((await repo.watchAll().first).map((r) => r.id), ['preset_neck']);
    });

    test('create, update, softDelete, restore, reorderItems, and preset guards',
        () async {
      // Validation errors on create.
      expect(
        (await repo.create(
          name: '',
          targetArea: '',
          level: '',
          items: const [],
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.create(
          name: 'Valid Name',
          targetArea: 'neck',
          level: 'gentle',
          items: const [
            RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 2),
          ],
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );

      // Valid create.
      final created = await repo.create(
        name: 'My Neck Flow',
        targetArea: 'neck',
        level: 'gentle',
        items: const [
          RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 30),
          RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 45),
        ],
      );
      final routineId = created.valueOrNull!;

      // Duplicate name rejected.
      expect(
        (await repo.create(
          name: 'my neck flow',
          targetArea: 'neck',
          level: 'gentle',
          items: const [
            RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 30),
          ],
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );

      // Update preset rejected; update missing returns NotFoundFailure; valid update succeeds.
      expect(
        (await repo.update(
          id: 'preset_neck',
          name: 'Hack',
          targetArea: 'neck',
          level: 'gentle',
          items: const [
            RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 30),
          ],
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.update(
          id: 'missing',
          name: 'Missing',
          targetArea: 'neck',
          level: 'gentle',
          items: const [
            RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 30),
          ],
        ))
            .failureOrNull,
        isA<NotFoundFailure>(),
      );

      final updated = await repo.update(
        id: routineId,
        name: 'My Neck Flow v2',
        targetArea: 'shoulders',
        level: 'moderate',
        items: const [
          RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 20),
          RoutineItemInput(exerciseId: 'ex_neck_1', durationSeconds: 25),
        ],
      );
      expect(updated.isSuccess, isTrue);

      // Reorder items.
      final detail = await repo.watchById(routineId).first;
      final itemIds = detail!.items.map((i) => i.item.id).toList();
      expect(
        (await repo.reorderItems(
          routineId: 'preset_neck',
          orderedItemIds: itemIds,
        ))
            .failureOrNull,
        isA<ValidationFailure>(),
      );
      expect(
        (await repo.reorderItems(
          routineId: 'missing',
          orderedItemIds: itemIds,
        ))
            .failureOrNull,
        isA<NotFoundFailure>(),
      );
      expect(
        (await repo.reorderItems(
          routineId: routineId,
          orderedItemIds: itemIds.reversed.toList(),
        ))
            .isSuccess,
        isTrue,
      );

      // Soft delete & restore + preset guards.
      expect((await repo.softDelete('preset_neck')).failureOrNull,
          isA<ValidationFailure>());
      expect((await repo.softDelete('missing')).failureOrNull,
          isA<NotFoundFailure>());
      expect((await repo.softDelete(routineId)).isSuccess, isTrue);
      expect(await repo.watchById(routineId).first, isNull);

      expect((await repo.restore('preset_neck')).failureOrNull,
          isA<ValidationFailure>());
      expect(
          (await repo.restore('missing')).failureOrNull, isA<NotFoundFailure>());
      expect((await repo.restore(routineId)).isSuccess, isTrue);
      expect(await repo.watchById(routineId).first, isNotNull);

      currentUid = null;
      expect(
        (await repo.reorderItems(
          routineId: routineId,
          orderedItemIds: itemIds,
        ))
            .failureOrNull,
        isA<UnauthorizedFailure>(),
      );
    });

    test('duplicatePreset handles missing preset and repeated copy naming',
        () async {
      expect(
        (await repo.duplicatePreset('missing')).failureOrNull,
        isA<NotFoundFailure>(),
      );

      final copy1 = await repo.duplicatePreset('preset_neck');
      expect(copy1.isSuccess, isTrue);
      final copy2 = await repo.duplicatePreset('preset_neck');
      expect(copy2.isSuccess, isTrue);

      final copy1Detail = await repo.watchById(copy1.valueOrNull!).first;
      final copy2Detail = await repo.watchById(copy2.valueOrNull!).first;
      expect(copy1Detail!.routine.name.length, lessThanOrEqualTo(40));
      expect(copy2Detail!.routine.name.length, lessThanOrEqualTo(40));
      expect(copy2Detail.routine.name, endsWith('(2)'));
    });
  });

  group('RemoteCollection & legacy remote mappers coverage', () {
    test('RemoteCollection deleteAll paginates and propagates failures',
        () async {
      final client = _MockFirestoreRestClient();
      final collection = RemoteCollection(
        client: client,
        uid: 'u1',
        collection: 'pain_entries',
      );

      // Page 1 returns 1 doc; deleteAll calls postList(':runQuery') and delete.
      when(() => client.postList(any(), data: any(named: 'data'))).thenAnswer(
        (_) async => const Success([
          {
            'document': {
              'name':
                  'projects/p/databases/(default)/documents/users/u1/pain_entries/doc1',
              'fields': {
                'updatedAt': {'timestampValue': '2026-03-01T10:00:00Z'},
              },
            },
          },
        ]),
      );
      when(() => client.delete(any()))
          .thenAnswer((_) async => const Success(null));

      final deleted = await collection.deleteAll();
      expect(deleted.valueOrNull, 1);

      // Failure during delete propagates.
      when(() => client.delete(any())).thenAnswer(
        (_) async => const Failure(ServerFailure(statusCode: 500, message: 'err')),
      );
      final failed = await collection.deleteAll();
      expect(failed.failureOrNull, isA<ServerFailure>());
    });

    test('legacy Firestore documents without triggers or skippedIds decode cleanly',
        () {
      final t0 = DateTime.utc(2026, 1, 1);
      final pain = PainEntryRemoteSource.fromRemote('p1', {
        'userId': 'u1',
        'createdAt': t0,
        'updatedAt': t0,
        'bodyArea': 'neck',
        'side': 'both',
        'painLevel': 5,
        'painType': 'ache',
        'loggedAt': t0,
      });
      expect(pain.triggersJson, isNull);
      expect(pain.note, isNull);

      final session = SessionLogRemoteSource.fromRemote('s1', {
        'userId': 'u1',
        'createdAt': t0,
        'updatedAt': t0,
        'bodyArea': 'neck',
        'startedAt': t0,
        'painBefore': 5,
        'exercisesCompleted': 2,
        'exercisesTotal': 3,
      });
      expect(session.skippedJson, isNull);
      expect(session.painAfter, isNull);
      expect(session.routineId, isNull);
    });
  });
}
