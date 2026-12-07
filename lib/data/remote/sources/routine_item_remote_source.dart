import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';

/// Typed Firestore remote source for `routine_items`.
class RoutineItemRemoteSource {
  /// Creates a [RoutineItemRemoteSource] scoped to [uid].
  RoutineItemRemoteSource({
    required FirestoreRestClient client,
    required String uid,
  }) : _collection = RemoteCollection(
          client: client,
          uid: uid,
          collection: collectionName,
        );

  /// Firestore subcollection name.
  static const String collectionName = 'routine_items';

  final RemoteCollection _collection;

  /// Converts a local [RoutineItem] row into a Firestore-ready map (without local sync fields).
  static Map<String, dynamic> toRemote(RoutineItem row) {
    return {
      'id': row.id,
      'userId': row.userId,
      'createdAt': row.createdAt.toUtc(),
      'updatedAt': row.updatedAt.toUtc(),
      'isDeleted': row.isDeleted,
      'routineId': row.routineId,
      'exerciseId': row.exerciseId,
      'position': row.position,
      'durationSeconds': row.durationSeconds,
    };
  }

  /// Converts a decoded Firestore document into a [RoutineItem] row.
  static RoutineItem fromRemote(String docId, Map<String, dynamic> map) {
    return RoutineItem(
      id: (map['id'] as String?) ?? docId,
      userId: map['userId'] as String,
      createdAt: (map['createdAt'] as DateTime).toUtc(),
      updatedAt: (map['updatedAt'] as DateTime).toUtc(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      routineId: map['routineId'] as String,
      exerciseId: map['exerciseId'] as String,
      position: map['position'] as int,
      durationSeconds: map['durationSeconds'] as int,
    );
  }

  /// Upserts [row] to Firestore.
  Future<Result<RoutineItem>> upsert(RoutineItem row) async {
    final res = await _collection.upsert(row.id, toRemote(row));
    return res.flatMap((doc) {
      try {
        return Success(fromRemote(doc.id, doc.data));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Lists routine items changed after [since].
  Future<Result<({List<RoutineItem> items, bool hasMore, DateTime? nextSince})>>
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
