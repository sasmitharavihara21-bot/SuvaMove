import 'package:drift/drift.dart';

/// Static, locally seeded mobility exercises (not synced to Firestore).
@TableIndex(name: 'idx_exercises_body_area', columns: {#bodyArea})
class ExercisesTable extends Table {
  /// Stable exercise identifier.
  TextColumn get id => text()();

  /// Display name of the exercise.
  TextColumn get name => text()();

  /// Target body area (e.g. `neck`, `lower_back`, `shoulders`).
  TextColumn get bodyArea => text()();

  /// Step-by-step movement instructions.
  TextColumn get instructions => text()();

  /// Recommended duration in seconds.
  IntColumn get durationSeconds => integer()();

  /// Difficulty level (`beginner`, `gentle`, or `moderate`).
  TextColumn get difficulty => text()();

  /// Key used to resolve the exercise illustration asset.
  TextColumn get illustrationKey => text()();

  /// General safety guidance for performing the movement.
  TextColumn get safetyNote => text()();

  /// Seed content version for idempotent upgrades.
  IntColumn get contentVersion => integer()();

  /// Symmetry mode (`both`, `oneSideTwice`, or `alternate`).
  TextColumn get sidesMode =>
      text().withDefault(const Constant('both'))();

  @override
  Set<Column<Object>> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
        'CHECK (duration_seconds > 0)',
      ];
}
