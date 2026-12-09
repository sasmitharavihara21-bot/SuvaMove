// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'pain_dao.dart';

// ignore_for_file: type=lint
mixin _$PainDaoMixin on DatabaseAccessor<AppDatabase> {
  $PainEntriesTable get painEntries => attachedDatabase.painEntries;
  PainDaoManager get managers => PainDaoManager(this);
}

class PainDaoManager {
  final _$PainDaoMixin _db;
  PainDaoManager(this._db);
  $$PainEntriesTableTableManager get painEntries =>
      $$PainEntriesTableTableManager(_db.attachedDatabase, _db.painEntries);
}
