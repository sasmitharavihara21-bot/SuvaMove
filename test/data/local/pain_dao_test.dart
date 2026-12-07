import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.inMemory();
  });

  tearDown(() async {
    await db.close();
  });

  PainEntriesCompanion makeEntry({
    required String id,
    String userId = 'u1',
    String bodyArea = 'neck',
    int painLevel = 4,
    DateTime? loggedAt,
    DateTime? updatedAt,
  }) {
    final now = updatedAt ?? DateTime.utc(2026, 1, 1, 9, 0);
    return PainEntriesCompanion.insert(
      id: id,
      userId: userId,
      createdAt: now,
      updatedAt: now,
      bodyArea: bodyArea,
      side: 'both',
      painLevel: painLevel,
      painType: 'stiff',
      loggedAt: loggedAt ?? now,
    );
  }

  group('PainDao', () {
    test('CRUD and soft-delete hides rows from watchAll', () async {
      await db.painDao.insertEntry(makeEntry(id: 'p1', painLevel: 5));
      await db.painDao.insertEntry(
        makeEntry(
          id: 'p2',
          painLevel: 3,
          loggedAt: DateTime.utc(2026, 1, 2, 9, 0),
        ),
      );

      final initial = await db.painDao.watchAll('u1').first;
      expect(initial.map((e) => e.id).toList(), ['p2', 'p1']);

      await db.painDao.softDelete('p1');
      final afterDelete = await db.painDao.watchAll('u1').first;
      expect(afterDelete.map((e) => e.id).toList(), ['p2']);
    });

    test('update bumps updatedAt and resets syncStatus to pending', () async {
      final t0 = DateTime.utc(2026, 1, 1, 9, 0);
      await db.painDao.insertEntry(makeEntry(id: 'p1', updatedAt: t0));
      await db.painDao.markSynced('p1');

      await db.painDao.updateEntry(
        const PainEntriesCompanion(
          id: Value('p1'),
          painLevel: Value(7),
        ),
      );

      final pending = await db.painDao.getPending();
      expect(pending, hasLength(1));
      expect(pending.first.painLevel, 7);
      expect(pending.first.syncStatus, SyncStatus.pending.value);
      expect(pending.first.updatedAt.isAfter(t0), isTrue);
    });

    test('getPending orders oldest updatedAt first and markFailed increments attempts', () async {
      await db.painDao.insertEntry(
        makeEntry(id: 'p2', updatedAt: DateTime.utc(2026, 1, 2)),
      );
      await db.painDao.insertEntry(
        makeEntry(id: 'p1', updatedAt: DateTime.utc(2026, 1, 1)),
      );

      final pending = await db.painDao.getPending();
      expect(pending.map((e) => e.id).toList(), ['p1', 'p2']);

      await db.painDao.markFailed('p1', 'timeout');
      await db.painDao.markFailed('p1', 'server 500');

      final afterFail = await db.painDao.getPending();
      final p1 = afterFail.firstWhere((e) => e.id == 'p1');
      expect(p1.syncStatus, SyncStatus.failed.value);
      expect(p1.syncAttempts, 2);
      expect(p1.lastError, 'server 500');

      await db.painDao.markSynced('p1');
      final afterSync = await db.painDao.getPending();
      expect(afterSync.map((e) => e.id).toList(), ['p2']);
    });

    test('upsertFromRemote applies last-write-wins in both directions', () async {
      final t1 = DateTime.utc(2026, 1, 2, 12, 0);
      await db.painDao.insertEntry(
        makeEntry(id: 'p1', painLevel: 4, updatedAt: t1),
      );

      // Older remote should NOT overwrite local pending row.
      final olderRemote = PainEntry(
        id: 'p1',
        userId: 'u1',
        createdAt: t1,
        updatedAt: t1.subtract(const Duration(hours: 1)),
        isDeleted: false,
        syncStatus: SyncStatus.synced.value,
        syncAttempts: 0,
        lastError: null,
        bodyArea: 'neck',
        side: 'both',
        painLevel: 9,
        painType: 'sharp',
        note: null,
        loggedAt: t1,
      );
      expect(await db.painDao.upsertFromRemote(olderRemote), isFalse);
      final afterOlder = await db.painDao.watchAll('u1').first;
      expect(afterOlder.first.painLevel, 4);
      expect(afterOlder.first.syncStatus, SyncStatus.pending.value);

      // Newer remote SHOULD win and mark row synced.
      final newerRemote = olderRemote.copyWith(
        updatedAt: t1.add(const Duration(hours: 1)),
        painLevel: 2,
      );
      expect(await db.painDao.upsertFromRemote(newerRemote), isTrue);
      final afterNewer = await db.painDao.watchAll('u1').first;
      expect(afterNewer.first.painLevel, 2);
      expect(afterNewer.first.syncStatus, SyncStatus.synced.value);
    });

    test('getLatestPerArea and getByDateRangeAndArea return expected rows', () async {
      await db.painDao.insertEntry(
        makeEntry(
          id: 'n1',
          bodyArea: 'neck',
          painLevel: 6,
          loggedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await db.painDao.insertEntry(
        makeEntry(
          id: 'n2',
          bodyArea: 'neck',
          painLevel: 3,
          loggedAt: DateTime.utc(2026, 1, 5),
        ),
      );
      await db.painDao.insertEntry(
        makeEntry(
          id: 'b1',
          bodyArea: 'lower_back',
          painLevel: 5,
          loggedAt: DateTime.utc(2026, 1, 3),
        ),
      );

      final latest = await db.painDao.getLatestPerArea('u1');
      expect(latest.keys, containsAll(['neck', 'lower_back']));
      expect(latest['neck']!.id, 'n2');
      expect(latest['lower_back']!.id, 'b1');

      final filtered = await db.painDao.getByDateRangeAndArea(
        'u1',
        from: DateTime.utc(2026, 1, 2),
        to: DateTime.utc(2026, 1, 6),
        bodyArea: 'neck',
      );
      expect(filtered.map((e) => e.id).toList(), ['n2']);
    });
  });
}
