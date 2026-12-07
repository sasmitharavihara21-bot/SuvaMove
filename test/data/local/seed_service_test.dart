import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/seed_service.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this._assets);

  final Map<String, String> _assets;

  @override
  Future<ByteData> load(String key) async {
    final content = _assets[key];
    if (content == null) {
      throw Exception('Asset not found: $key');
    }
    final bytes = Uint8List.fromList(utf8.encode(content));
    return ByteData.sublistView(bytes);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  group('SeedService', () {
    test(
      'seeds 28 exercises across 6 areas and 8 valid preset routines',
      () async {
        final result = await SeedService(db).seed();
        expect(result, isA<Success<SeedSummary>>());
        final summary = result.getOrNull()!;

        expect(summary.insertedExercises, 28);
        expect(summary.insertedRoutines, 8);
        expect(summary.insertedRoutineItems, greaterThan(0));

        final exercises = await db.exerciseDao.getAll();
        expect(exercises, hasLength(28));

        final counts = <String, int>{};
        for (final ex in exercises) {
          counts[ex.bodyArea] = (counts[ex.bodyArea] ?? 0) + 1;
        }
        expect(counts, {
          'neck': 5,
          'shoulders': 5,
          'upperBack': 4,
          'lowerBack': 5,
          'wrists': 4,
          'legs': 5,
        });

        final routines = await db.routineDao
            .watchAll(SeedService.presetUserId)
            .first;
        expect(routines, hasLength(8));

        final exerciseIds = exercises.map((e) => e.id).toSet();
        for (final routine in routines) {
          expect(routine.isPreset, isTrue);
          expect(routine.syncStatus, SyncStatus.synced.value);
          final items = await db.routineDao
              .watchItemsForRoutine(routine.id)
              .first;
          expect(items, isNotEmpty);
          for (final item in items) {
            expect(exerciseIds.contains(item.exerciseId), isTrue);
            expect(item.syncStatus, SyncStatus.synced.value);
          }
        }
      },
    );

    test(
      'running seed twice creates no duplicates and presets stay synced',
      () async {
        await SeedService(db).seed();
        final second = await SeedService(db).seed();

        final summary = second.getOrNull()!;
        expect(summary.insertedExercises, 0);
        expect(summary.updatedExercises, 0);
        expect(summary.skippedExercises, 28);
        expect(summary.insertedRoutines, 0);
        expect(summary.insertedRoutineItems, 0);

        expect(await db.exerciseDao.getAll(), hasLength(28));
        expect(
          await db.routineDao.watchAll(SeedService.presetUserId).first,
          hasLength(8),
        );
        expect(await db.routineDao.getPendingRoutines(), isEmpty);
        expect(await db.routineDao.getPendingItems(), isEmpty);
      },
    );

    test('version bump updates exercise content', () async {
      final v1Bundle = _FakeAssetBundle({
        'assets/data/exercises.json': jsonEncode([
          {
            'id': 'neck_chin_tuck',
            'name': 'Seated Chin Tuck',
            'bodyArea': 'neck',
            'instructions': ['Step 1', 'Step 2'],
            'durationSeconds': 30,
            'difficulty': 'gentle',
            'illustrationKey': 'neck_chin_tuck',
            'safetyNote': 'Stop if sharp pain occurs.',
          },
        ]),
        'assets/data/routines.json': jsonEncode([]),
      });

      final v2Bundle = _FakeAssetBundle({
        'assets/data/exercises.json': jsonEncode([
          {
            'id': 'neck_chin_tuck',
            'name': 'Seated Chin Tuck Updated',
            'bodyArea': 'neck',
            'instructions': ['Step 1', 'Step 2', 'Step 3'],
            'durationSeconds': 45,
            'difficulty': 'gentle',
            'illustrationKey': 'neck_chin_tuck',
            'safetyNote': 'Stop if sharp pain occurs.',
          },
        ]),
        'assets/data/routines.json': jsonEncode([]),
      });

      final first = await SeedService(
        db,
        bundle: v1Bundle,
        contentVersion: 1,
      ).seed();
      expect(first.getOrNull()!.insertedExercises, 1);

      final second = await SeedService(
        db,
        bundle: v2Bundle,
        contentVersion: 2,
      ).seed();
      expect(second.getOrNull()!.updatedExercises, 1);

      final updated = await db.exerciseDao.getById('neck_chin_tuck');
      expect(updated?.name, 'Seated Chin Tuck Updated');
      expect(updated?.durationSeconds, 45);
      expect(updated?.contentVersion, 2);
    });

    test(
      'throws StateError in debug when routine references unknown exercise',
      () async {
        final invalidBundle = _FakeAssetBundle({
          'assets/data/exercises.json': jsonEncode([]),
          'assets/data/routines.json': jsonEncode([
            {
              'id': 'bad_routine',
              'name': 'Bad Routine',
              'targetArea': 'neck',
              'level': 'gentle',
              'description': 'Invalid reference test',
              'items': [
                {'exerciseId': 'nonexistent_ex', 'durationSeconds': 30},
              ],
            },
          ]),
        });

        await expectLater(
          SeedService(db, bundle: invalidBundle).seed(),
          throwsA(isA<StateError>()),
        );
      },
    );
  });
}
