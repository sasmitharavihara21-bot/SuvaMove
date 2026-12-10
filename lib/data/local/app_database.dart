import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:suvamove/data/local/daos/break_dao.dart';
import 'package:suvamove/data/local/daos/exercise_dao.dart';
import 'package:suvamove/data/local/daos/favourite_dao.dart';
import 'package:suvamove/data/local/daos/pain_dao.dart';
import 'package:suvamove/data/local/daos/profile_dao.dart';
import 'package:suvamove/data/local/daos/routine_dao.dart';
import 'package:suvamove/data/local/daos/session_dao.dart';
import 'package:suvamove/data/local/daos/sync_meta_dao.dart';
import 'package:suvamove/data/local/tables/break_schedules_table.dart';
import 'package:suvamove/data/local/tables/exercises_table.dart';
import 'package:suvamove/data/local/tables/favourites_table.dart';
import 'package:suvamove/data/local/tables/pain_entries_table.dart';
import 'package:suvamove/data/local/tables/routine_items_table.dart';
import 'package:suvamove/data/local/tables/routines_table.dart';
import 'package:suvamove/data/local/tables/session_logs_table.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/local/tables/sync_meta_table.dart';
import 'package:suvamove/data/local/tables/user_profiles_table.dart';

part 'app_database.g.dart';

/// Offline-first SQLite database (single source of truth) managed with Drift.
@DriftDatabase(
  tables: [
    ExercisesTable,
    PainEntries,
    Routines,
    RoutineItems,
    BreakSchedules,
    SessionLogs,
    Favourites,
    UserProfiles,
    SyncMeta,
  ],
  daos: [
    PainDao,
    ExerciseDao,
    RoutineDao,
    BreakDao,
    SessionDao,
    FavouriteDao,
    ProfileDao,
    SyncMetaDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  /// Opens the production SQLite database in the app documents directory.
  AppDatabase() : super(_openConnection());

  /// Opens an ephemeral in-memory database for unit and widget tests.
  AppDatabase.inMemory() : super(NativeDatabase.memory());

  /// Opens a database with a custom [QueryExecutor] (used for migration tests).
  AppDatabase.forTesting(super.e);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (Migrator m) async {
          await m.createAll();
        },
        onUpgrade: (Migrator m, int from, int to) async {
          if (from < 2 && await _tableExists('pain_entries')) {
            await m.addColumn(painEntries, painEntries.triggersJson);
          }
          if (from < 3) {
            if (await _tableExists('exercises_table')) {
              await m.addColumn(exercisesTable, exercisesTable.sidesMode);
            }
            if (await _tableExists('session_logs')) {
              await m.addColumn(sessionLogs, sessionLogs.skippedJson);
            }
          }
        },
        beforeOpen: (OpeningDetails details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<bool> _tableExists(String tableName) async {
    final row = await customSelect(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = ?",
      variables: [Variable.withString(tableName)],
    ).getSingleOrNull();
    return row != null;
  }

  /// Permanently removes all local rows owned by [userId] while preserving
  /// seeded exercises and preset routines.
  Future<void> deleteAllForUser(String userId) {
    return transaction(() async {
      await (delete(routineItems)..where((t) => t.userId.equals(userId))).go();
      await (delete(routines)
            ..where(
              (t) => t.userId.equals(userId) & t.isPreset.equals(false),
            ))
          .go();
      await (delete(painEntries)..where((t) => t.userId.equals(userId))).go();
      await (delete(breakSchedules)..where((t) => t.userId.equals(userId)))
          .go();
      await (delete(sessionLogs)..where((t) => t.userId.equals(userId))).go();
      await (delete(favourites)..where((t) => t.userId.equals(userId))).go();
      await (delete(userProfiles)..where((t) => t.uid.equals(userId))).go();
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'suvamove.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
