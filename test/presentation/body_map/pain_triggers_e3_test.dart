import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/theme/suva_theme.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_value_codec.dart';
import 'package:suvamove/data/remote/sources/pain_entry_remote_source.dart';
import 'package:suvamove/data/repositories/pain_repository.dart';
import 'package:suvamove/data/repositories/sync_requester.dart';
import 'package:suvamove/domain/models/body_enums.dart';
import 'package:suvamove/presentation/body_map/log_pain_sheet.dart';
import 'package:suvamove/presentation/insights/pain_history_screen.dart';
import 'package:suvamove/providers/feature_providers.dart';
import 'package:suvamove/providers/repository_providers.dart';
import 'package:suvamove/providers/routine_library_providers.dart';
import 'package:uuid/uuid.dart';

class _NoOpSyncRequester implements SyncRequester {
  @override
  void requestSync() {}
}

class _MockPainRepository extends Mock implements PainRepository {}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  final now = DateTime.utc(2026, 5, 10, 14, 0);

  PainEntry makeEntry({
    required String id,
    String bodyArea = 'neck',
    String side = 'left',
    int painLevel = 6,
    String painType = 'ache',
    String? triggersJson,
    DateTime? loggedAt,
  }) {
    final t = loggedAt ?? now;
    return PainEntry(
      id: id,
      userId: 'u1',
      createdAt: t,
      updatedAt: t,
      isDeleted: false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      bodyArea: bodyArea,
      side: side,
      painLevel: painLevel,
      painType: painType,
      note: 'Sample note',
      triggersJson: triggersJson,
      loggedAt: t,
    );
  }

  test('AppDatabase migrates v1 -> v2 preserving existing pain_entries rows',
      () async {
    final tempDir = await Directory.systemTemp.createTemp('suvamove_v1_mig_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final dbFile = File('${tempDir.path}/v1.sqlite');

    final db = AppDatabase.forTesting(
      NativeDatabase(
        dbFile,
        setup: (rawDb) {
          rawDb.execute('''
            CREATE TABLE IF NOT EXISTS pain_entries (
              id TEXT NOT NULL PRIMARY KEY,
              user_id TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              updated_at INTEGER NOT NULL,
              is_deleted INTEGER NOT NULL DEFAULT 0 CHECK (is_deleted IN (0, 1)),
              sync_status TEXT NOT NULL DEFAULT 'pending',
              sync_attempts INTEGER NOT NULL DEFAULT 0,
              last_error TEXT NULL,
              body_area TEXT NOT NULL,
              side TEXT NOT NULL,
              pain_level INTEGER NOT NULL,
              pain_type TEXT NOT NULL,
              note TEXT NULL,
              logged_at INTEGER NOT NULL,
              CHECK (pain_level BETWEEN 0 AND 10)
            );
          ''');
          rawDb.execute('''
            INSERT INTO pain_entries (
              id, user_id, created_at, updated_at, is_deleted,
              sync_status, sync_attempts, last_error,
              body_area, side, pain_level, pain_type, note, logged_at
            ) VALUES (
              'v1_row', 'u1', 1778400000, 1778400000, 0,
              'synced', 0, NULL,
              'neck', 'left', 6, 'stiff', 'Old v1 note', 1778400000
            );
          ''');
          rawDb.execute('PRAGMA user_version = 1;');
        },
      ),
    );
    addTearDown(db.close);

    final rows = await db.select(db.painEntries).get();
    expect(rows.length, 1);
    expect(rows.first.id, 'v1_row');
    expect(rows.first.note, 'Old v1 note');
    expect(rows.first.triggersJson, isNull);

    final repo = PainRepository(
      painDao: db.painDao,
      getCurrentUserId: () => 'u1',
      uuid: const Uuid(),
      clock: () => now,
      syncRequester: _NoOpSyncRequester(),
    );
    final createRes = await repo.create(
      bodyArea: 'neck',
      side: 'both',
      painLevel: 5,
      painType: 'ache',
      triggers: [PainTrigger.longSitting.key, PainTrigger.stress.key],
    );
    expect(createRes.isSuccess, isTrue);

    final allAfter = await db.select(db.painEntries).get();
    expect(allAfter.length, 2);
    final inserted = allAfter.firstWhere((e) => e.id != 'v1_row');
    expect(
      PainTrigger.decodeJsonList(inserted.triggersJson),
      [PainTrigger.longSitting.key, PainTrigger.stress.key],
    );
  });

  test('PainEntryRemoteSource round-trips triggers and tolerates missing field',
      () {
    final row = makeEntry(
      id: 'p_trig',
      triggersJson: '["long_sitting","screen_time"]',
    );

    final remoteMap = PainEntryRemoteSource.toRemote(row);
    expect(remoteMap['triggers'], ['long_sitting', 'screen_time']);

    final firestoreJson = FirestoreValueCodec.encodeFields(remoteMap);
    final decodedFields = FirestoreValueCodec.decodeFields(firestoreJson);
    final restored = PainEntryRemoteSource.fromRemote('p_trig', decodedFields);
    expect(
      PainTrigger.decodeJsonList(restored.triggersJson),
      ['long_sitting', 'screen_time'],
    );

    // Old Firestore document without 'triggers' field decodes cleanly.
    final legacyMap = Map<String, dynamic>.from(remoteMap)..remove('triggers');
    final restoredLegacy =
        PainEntryRemoteSource.fromRemote('p_legacy', legacyMap);
    expect(restoredLegacy.triggersJson, isNull);
  });

  test('PainRepository validates max 3 triggers and known keys only', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repo = PainRepository(
      painDao: db.painDao,
      getCurrentUserId: () => 'u1',
      uuid: const Uuid(),
      clock: () => now,
      syncRequester: _NoOpSyncRequester(),
    );

    final tooMany = await repo.create(
      bodyArea: 'neck',
      side: 'both',
      painLevel: 5,
      painType: 'stiff',
      triggers: [
        PainTrigger.longSitting.key,
        PainTrigger.workout.key,
        PainTrigger.stress.key,
        PainTrigger.poorSleep.key,
      ],
    );
    expect(tooMany.isFailure, isTrue);
    expect((tooMany as Failure).failure, isA<ValidationFailure>());

    final unknown = await repo.create(
      bodyArea: 'neck',
      side: 'both',
      painLevel: 5,
      painType: 'stiff',
      triggers: ['unknown_tag'],
    );
    expect(unknown.isFailure, isTrue);
    expect((unknown as Failure).failure, isA<ValidationFailure>());

    final valid = await repo.create(
      bodyArea: 'neck',
      side: 'both',
      painLevel: 5,
      painType: 'stiff',
      triggers: [
        PainTrigger.longSitting.key,
        PainTrigger.workout.key,
        PainTrigger.stress.key,
      ],
    );
    expect(valid.isSuccess, isTrue);
  });

  testWidgets(
      'LogPainBottomSheet defaults to last entry, "Same as last time" fills tags, enforces max 3, keeps Save reachable at 360x640 2.0x, and suggests routine only when level >= 4',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final mockRepo = _MockPainRepository();
    String? pushedRoute;

    when(
      () => mockRepo.create(
        bodyArea: any(named: 'bodyArea'),
        side: any(named: 'side'),
        painLevel: any(named: 'painLevel'),
        painType: any(named: 'painType'),
        note: any(named: 'note'),
        triggers: any(named: 'triggers'),
        loggedAt: any(named: 'loggedAt'),
      ),
    ).thenAnswer((_) async => const Success('saved_1'));

    final lastNeck = makeEntry(
      id: 'last_neck',
      bodyArea: 'neck',
      side: 'left',
      painLevel: 7,
      painType: 'ache',
      triggersJson: '["long_sitting","screen_time"]',
      loggedAt: now.subtract(const Duration(days: 1)),
    );

    final router = GoRouter(
      initialLocation: '/host',
      routes: [
        GoRoute(
          path: '/host',
          builder: (_, _) => Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showLogPainSheet(
                    context,
                    zone: BodyMapZone.neck,
                  ),
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/session/:id',
          builder: (_, state) {
            pushedRoute = state.uri.toString();
            return const Scaffold(body: Text('Session Stub'));
          },
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          painRepositoryProvider.overrideWithValue(mockRepo),
          clockProvider.overrideWithValue(() => now),
          latestPainPerAreaProvider.overrideWith(
            (_) => Stream.value({'neck': lastNeck}),
          ),
          routineSummariesProvider.overrideWith((_) => Stream.value(const [])),
        ],
        child: MaterialApp.router(
          theme: SuvaTheme.light(),
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Defaults slider to last entry (7/10)
    expect(find.textContaining('7 / 10'), findsOneWidget);

    // Tap "Same as last time" fills level, type, side & triggers
    await tester.tap(find.text('Same as last time'));
    await tester.pumpAndSettle();

    // Save entry is immediately reachable WITHOUT scrolling at 360x640 2.0x text scale!
    final saveBtn = find.widgetWithText(FilledButton, 'Save entry');
    expect(saveBtn, findsOneWidget);

    // Selecting a 3rd trigger works, 4th shows max-3 error
    final scrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      find.text('Stress'),
      120,
      scrollable: scrollable.last,
      continuous: true,
    );
    await tester.ensureVisible(find.text('Stress'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Stress'));
    await tester.pump();

    await tester.ensureVisible(find.text('Poor sleep'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Poor sleep'));
    await tester.pump();
    expect(find.text('You can select up to 3 triggers.'), findsOneWidget);

    // Tap Save without needing to scroll down to the button
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();

    verify(
      () => mockRepo.create(
        bodyArea: 'neck',
        side: 'left',
        painLevel: 7,
        painType: 'ache',
        note: any(named: 'note'),
        triggers: ['long_sitting', 'screen_time', 'stress'],
        loggedAt: now,
      ),
    ).called(1);

    // Level >= 4 shows calm dismissible routine suggestion action
    expect(find.text('Try Neck release · 5 min'), findsOneWidget);
    await tester.tap(find.text('Try Neck release · 5 min'));
    await tester.pumpAndSettle();
    expect(pushedRoute, '/session/preset_neck_release');

    // Return and test level < 4 -> NO routine suggestion shown
    router.go('/host');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open Sheet'));
    await tester.pumpAndSettle();

    // Decrease pain from 7 -> 3
    final decBtn = find.bySemanticsLabel('Decrease pain level');
    for (var i = 0; i < 4; i++) {
      await tester.tap(decBtn);
      await tester.pump();
    }
    expect(find.textContaining('3 / 10'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Save entry'));
    await tester.pumpAndSettle();

    expect(find.text('Entry saved'), findsOneWidget);
    expect(find.text('Try Neck release · 5 min'), findsNothing);
  });

  testWidgets('PainHistoryScreen renders trigger chips and filters by tag',
      (tester) async {
    final entries = [
      makeEntry(
        id: 'p1',
        bodyArea: 'neck',
        painLevel: 6,
        triggersJson: '["long_sitting","stress"]',
        loggedAt: now.subtract(const Duration(hours: 1)),
      ),
      makeEntry(
        id: 'p2',
        bodyArea: 'legs',
        painLevel: 4,
        triggersJson: '["workout"]',
        loggedAt: now.subtract(const Duration(hours: 2)),
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          painEntriesProvider.overrideWith((_) => Stream.value(entries)),
        ],
        child: MaterialApp(
          theme: SuvaTheme.light(),
          home: const PainHistoryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both entries visible initially with their tag chips
    expect(find.byKey(const ValueKey('p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('p2')), findsOneWidget);

    // Filter by "Workout" tag chip -> only p2 remains
    final workoutFilterChip = find.widgetWithText(ChoiceChip, 'Workout');
    await tester.ensureVisible(workoutFilterChip);
    await tester.pumpAndSettle();
    await tester.tap(workoutFilterChip);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('p1')), findsNothing);
    expect(find.byKey(const ValueKey('p2')), findsOneWidget);
  });
}
