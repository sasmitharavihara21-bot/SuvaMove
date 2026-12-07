import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';

/// Typed Firestore remote source for `break_schedules`.
class BreakScheduleRemoteSource {
  /// Creates a [BreakScheduleRemoteSource] scoped to [uid].
  BreakScheduleRemoteSource({
    required FirestoreRestClient client,
    required String uid,
  }) : _collection = RemoteCollection(
          client: client,
          uid: uid,
          collection: collectionName,
        );

  /// Firestore subcollection name.
  static const String collectionName = 'break_schedules';

  final RemoteCollection _collection;

  /// Converts a local [BreakSchedule] row into a Firestore-ready map (without local sync fields).
  static Map<String, dynamic> toRemote(BreakSchedule row) {
    return {
      'id': row.id,
      'userId': row.userId,
      'createdAt': row.createdAt.toUtc(),
      'updatedAt': row.updatedAt.toUtc(),
      'isDeleted': row.isDeleted,
      'label': row.label,
      'intervalMinutes': row.intervalMinutes,
      'startMinuteOfDay': row.startMinuteOfDay,
      'endMinuteOfDay': row.endMinuteOfDay,
      'daysMask': row.daysMask,
      'routineId': row.routineId,
      'enabled': row.enabled,
    };
  }

  /// Converts a decoded Firestore document into a [BreakSchedule] row.
  static BreakSchedule fromRemote(String docId, Map<String, dynamic> map) {
    return BreakSchedule(
      id: (map['id'] as String?) ?? docId,
      userId: map['userId'] as String,
      createdAt: (map['createdAt'] as DateTime).toUtc(),
      updatedAt: (map['updatedAt'] as DateTime).toUtc(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      label: map['label'] as String,
      intervalMinutes: map['intervalMinutes'] as int,
      startMinuteOfDay: map['startMinuteOfDay'] as int,
      endMinuteOfDay: map['endMinuteOfDay'] as int,
      daysMask: map['daysMask'] as int,
      routineId: map['routineId'] as String?,
      enabled: (map['enabled'] as bool?) ?? true,
    );
  }

  /// Upserts [row] to Firestore.
  Future<Result<BreakSchedule>> upsert(BreakSchedule row) async {
    final res = await _collection.upsert(row.id, toRemote(row));
    return res.flatMap((doc) {
      try {
        return Success(fromRemote(doc.id, doc.data));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Lists break schedules changed after [since].
  Future<Result<({List<BreakSchedule> items, bool hasMore, DateTime? nextSince})>>
      listChangedSince(DateTime? since, {int pageSize = 100}) async {
    final res = await _collection.listChangedSince(since, pageSize: pageSize);
    return res.flatMap((page) {
      try {
        final items = page.documents
            .map((d) => fromRemote(d.id, d.data))
            .toList();
        return Success((
          items: items,
          hasMore: page.hasMore,
          nextSince: page.nextSince,
        ));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Deletes a single remote document by [docId].
  Future<Result<void>> delete(String docId) => _collection.delete(docId);

  /// Deletes all remote documents in this collection.
  Future<Result<int>> deleteAll() => _collection.deleteAll();
}
