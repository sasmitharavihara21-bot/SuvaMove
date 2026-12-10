import 'dart:convert';

import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';

/// Typed Firestore remote source for `session_logs`.
class SessionLogRemoteSource {
  /// Creates a [SessionLogRemoteSource] scoped to [uid].
  SessionLogRemoteSource({
    required FirestoreRestClient client,
    required String uid,
  }) : _collection = RemoteCollection(
          client: client,
          uid: uid,
          collection: collectionName,
        );

  /// Firestore subcollection name.
  static const String collectionName = 'session_logs';

  final RemoteCollection _collection;

  /// Converts a local [SessionLog] row into a Firestore-ready map (without local sync fields).
  static Map<String, dynamic> toRemote(SessionLog row) {
    return {
      'id': row.id,
      'userId': row.userId,
      'createdAt': row.createdAt.toUtc(),
      'updatedAt': row.updatedAt.toUtc(),
      'isDeleted': row.isDeleted,
      'routineId': row.routineId,
      'bodyArea': row.bodyArea,
      'startedAt': row.startedAt.toUtc(),
      'completedAt': row.completedAt?.toUtc(),
      'painBefore': row.painBefore,
      'painAfter': row.painAfter,
      'exercisesCompleted': row.exercisesCompleted,
      'exercisesTotal': row.exercisesTotal,
      'skippedIds': decodeSkippedJson(row.skippedJson),
    };
  }

  /// Decodes a nullable JSON list of skipped exercise IDs.
  static List<String> decodeSkippedJson(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
    } catch (_) {
      // Ignore malformed JSON.
    }
    return const [];
  }

  /// Encodes skipped exercise IDs as JSON, or `null` when empty.
  static String? encodeSkippedJson(List<String> ids) {
    if (ids.isEmpty) return null;
    return jsonEncode(ids);
  }

  /// Converts a decoded Firestore document into a [SessionLog] row.
  static SessionLog fromRemote(String docId, Map<String, dynamic> map) {
    final rawSkipped = map['skippedIds'];
    final skippedIds = rawSkipped is List
        ? rawSkipped.whereType<String>().toList()
        : const <String>[];

    return SessionLog(
      id: (map['id'] as String?) ?? docId,
      userId: map['userId'] as String,
      createdAt: (map['createdAt'] as DateTime).toUtc(),
      updatedAt: (map['updatedAt'] as DateTime).toUtc(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      routineId: map['routineId'] as String?,
      bodyArea: map['bodyArea'] as String,
      startedAt: (map['startedAt'] as DateTime).toUtc(),
      completedAt: (map['completedAt'] as DateTime?)?.toUtc(),
      painBefore: map['painBefore'] as int,
      painAfter: map['painAfter'] as int?,
      exercisesCompleted: map['exercisesCompleted'] as int,
      exercisesTotal: map['exercisesTotal'] as int,
      skippedJson: encodeSkippedJson(skippedIds),
    );
  }

  /// Upserts [row] to Firestore.
  Future<Result<SessionLog>> upsert(SessionLog row) async {
    final res = await _collection.upsert(row.id, toRemote(row));
    return res.flatMap((doc) {
      try {
        return Success(fromRemote(doc.id, doc.data));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Lists session logs changed after [since].
  Future<Result<({List<SessionLog> items, bool hasMore, DateTime? nextSince})>>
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
