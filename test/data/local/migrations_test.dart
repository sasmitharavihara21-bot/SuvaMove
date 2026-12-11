import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';

void main() {
  test('AppDatabase migrates v1 -> v3 preserving all rows and defaults',
      () async {
    final executor = NativeDatabase.memory(
      setup: (rawDb) {
        rawDb.execute('''
          CREATE TABLE exercises_table (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL,
            body_area TEXT NOT NULL,
            instructions TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL,
            difficulty TEXT NOT NULL,
            illustration_key TEXT NOT NULL,
            safety_note TEXT NOT NULL,
            content_version INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          CREATE TABLE pain_entries (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            body_area TEXT NOT NULL,
            side TEXT NOT NULL,
            pain_level INTEGER NOT NULL,
            pain_type TEXT NOT NULL,
            note TEXT,
            logged_at INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          CREATE TABLE session_logs (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            routine_id TEXT,
            body_area TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            completed_at INTEGER,
            pain_before INTEGER NOT NULL,
            pain_after INTEGER,
            exercises_completed INTEGER NOT NULL,
            exercises_total INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          INSERT INTO exercises_table (
            id, name, body_area, instructions, duration_seconds,
            difficulty, illustration_key, safety_note, content_version
          ) VALUES (
            'ex_v1', 'Chin tuck v1', 'neck', 'Tuck chin.', 30,
            'gentle', 'neck_chin_tuck', 'Stop if sharp.', 1
          );
        ''');
        rawDb.execute('''
          INSERT INTO pain_entries (
            id, user_id, created_at, updated_at, body_area,
            side, pain_level, pain_type, note, logged_at
          ) VALUES (
            'pain_v1', 'u1', 1700000000, 1700000000, 'neck',
            'both', 6, 'stiff', 'Morning stiffness', 1700000000
          );
        ''');
        rawDb.execute('''
          INSERT INTO session_logs (
            id, user_id, created_at, updated_at, body_area,
            started_at, pain_before, exercises_completed, exercises_total
          ) VALUES (
            'sess_v1', 'u1', 1700000000, 1700000000, 'neck',
            1700000000, 6, 3, 3
          );
        ''');
        rawDb.execute('PRAGMA user_version = 1;');
      },
    );

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final ex = await db.exerciseDao.getById('ex_v1');
    expect(ex, isNotNull);
    expect(ex!.name, 'Chin tuck v1');
    expect(ex.sidesMode, 'both');

    final pains = await db.painDao.watchAll('u1').first;
    expect(pains.length, 1);
    expect(pains.first.id, 'pain_v1');
    expect(pains.first.painLevel, 6);
    expect(pains.first.triggersJson, isNull);

    final sessions = await db.sessionDao.watchAll('u1').first;
    expect(sessions.length, 1);
    expect(sessions.first.id, 'sess_v1');
    expect(sessions.first.skippedJson, isNull);
  });

  test('AppDatabase migrates v2 -> v3 preserving existing triggers and rows',
      () async {
    final executor = NativeDatabase.memory(
      setup: (rawDb) {
        rawDb.execute('''
          CREATE TABLE exercises_table (
            id TEXT NOT NULL PRIMARY KEY,
            name TEXT NOT NULL,
            body_area TEXT NOT NULL,
            instructions TEXT NOT NULL,
            duration_seconds INTEGER NOT NULL,
            difficulty TEXT NOT NULL,
            illustration_key TEXT NOT NULL,
            safety_note TEXT NOT NULL,
            content_version INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          CREATE TABLE pain_entries (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            body_area TEXT NOT NULL,
            side TEXT NOT NULL,
            pain_level INTEGER NOT NULL,
            pain_type TEXT NOT NULL,
            note TEXT,
            triggers_json TEXT,
            logged_at INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          CREATE TABLE session_logs (
            id TEXT NOT NULL PRIMARY KEY,
            user_id TEXT NOT NULL,
            created_at INTEGER NOT NULL,
            updated_at INTEGER NOT NULL,
            is_deleted INTEGER NOT NULL DEFAULT 0,
            sync_status TEXT NOT NULL DEFAULT 'pending',
            sync_attempts INTEGER NOT NULL DEFAULT 0,
            last_error TEXT,
            routine_id TEXT,
            body_area TEXT NOT NULL,
            started_at INTEGER NOT NULL,
            completed_at INTEGER,
            pain_before INTEGER NOT NULL,
            pain_after INTEGER,
            exercises_completed INTEGER NOT NULL,
            exercises_total INTEGER NOT NULL
          );
        ''');
        rawDb.execute('''
          INSERT INTO pain_entries (
            id, user_id, created_at, updated_at, body_area,
            side, pain_level, pain_type, triggers_json, logged_at
          ) VALUES (
            'pain_v2', 'u1', 1700000000, 1700000000, 'wrists',
            'right', 5, 'sore', '["screen_time"]', 1700000000
          );
        ''');
        rawDb.execute('''
          INSERT INTO exercises_table (
            id, name, body_area, instructions, duration_seconds,
            difficulty, illustration_key, safety_note, content_version
          ) VALUES (
            'ex_v2', 'Wrist flex', 'wrists', 'Stretch.', 45,
            'gentle', 'wrists_flexor_stretch', 'Stop if sharp.', 1
          );
        ''');
        rawDb.execute('PRAGMA user_version = 2;');
      },
    );

    final db = AppDatabase.forTesting(executor);
    addTearDown(db.close);

    final pains = await db.painDao.watchAll('u1').first;
    expect(pains.single.triggersJson, '["screen_time"]');

    final ex = await db.exerciseDao.getById('ex_v2');
    expect(ex!.sidesMode, 'both');
  });

  test('AppDatabase v3 onCreate creates full schema cleanly', () async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    expect(db.schemaVersion, 3);
    expect(await db.exerciseDao.watchAll().first, isEmpty);
  });
}
