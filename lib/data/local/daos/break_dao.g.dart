// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'break_dao.dart';

// ignore_for_file: type=lint
mixin _$BreakDaoMixin on DatabaseAccessor<AppDatabase> {
  $RoutinesTable get routines => attachedDatabase.routines;
  $BreakSchedulesTable get breakSchedules => attachedDatabase.breakSchedules;
  BreakDaoManager get managers => BreakDaoManager(this);
}

class BreakDaoManager {
  final _$BreakDaoMixin _db;
  BreakDaoManager(this._db);
  $$RoutinesTableTableManager get routines =>
      $$RoutinesTableTableManager(_db.attachedDatabase, _db.routines);
  $$BreakSchedulesTableTableManager get breakSchedules =>
      $$BreakSchedulesTableTableManager(
        _db.attachedDatabase,
        _db.breakSchedules,
      );
}
