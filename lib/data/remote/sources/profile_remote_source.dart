import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';

/// Typed Firestore remote source for `profile`.
class ProfileRemoteSource {
  /// Creates a [ProfileRemoteSource] scoped to [uid].
  ProfileRemoteSource({
    required FirestoreRestClient client,
    required String uid,
  }) : _collection = RemoteCollection(
          client: client,
          uid: uid,
          collection: collectionName,
        );

  /// Firestore subcollection name.
  static const String collectionName = 'profile';

  final RemoteCollection _collection;

  /// Converts a local [UserProfile] row into a Firestore-ready map (without local sync fields).
  static Map<String, dynamic> toRemote(UserProfile row) {
    return {
      'id': row.uid,
      'uid': row.uid,
      'userId': row.userId,
      'createdAt': row.createdAt.toUtc(),
      'updatedAt': row.updatedAt.toUtc(),
      'isDeleted': row.isDeleted,
      'displayName': row.displayName,
      'workType': row.workType,
      'painAreasJson': row.painAreasJson,
      'darkModePref': row.darkModePref,
      'remindersEnabled': row.remindersEnabled,
      'disclaimerAcceptedAt': row.disclaimerAcceptedAt?.toUtc(),
    };
  }

  /// Converts a decoded Firestore document into a [UserProfile] row.
  static UserProfile fromRemote(String docId, Map<String, dynamic> map) {
    final resolvedUid = (map['uid'] as String?) ?? (map['id'] as String?) ?? docId;
    return UserProfile(
      uid: resolvedUid,
      userId: (map['userId'] as String?) ?? resolvedUid,
      createdAt: (map['createdAt'] as DateTime).toUtc(),
      updatedAt: (map['updatedAt'] as DateTime).toUtc(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      displayName: map['displayName'] as String,
      workType: map['workType'] as String,
      painAreasJson: (map['painAreasJson'] as String?) ?? '[]',
      darkModePref: (map['darkModePref'] as String?) ?? 'system',
      remindersEnabled: (map['remindersEnabled'] as bool?) ?? true,
      disclaimerAcceptedAt: (map['disclaimerAcceptedAt'] as DateTime?)?.toUtc(),
    );
  }

  /// Upserts [row] to Firestore.
  Future<Result<UserProfile>> upsert(UserProfile row) async {
    final res = await _collection.upsert(row.uid, toRemote(row));
    return res.flatMap((doc) {
      try {
        return Success(fromRemote(doc.id, doc.data));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Lists profiles changed after [since].
  Future<Result<({List<UserProfile> items, bool hasMore, DateTime? nextSince})>>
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
