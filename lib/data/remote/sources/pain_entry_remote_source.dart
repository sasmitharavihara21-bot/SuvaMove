import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/local/app_database.dart';
import 'package:suvamove/data/local/tables/sync_columns.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';
import 'package:suvamove/domain/models/body_enums.dart';

/// Typed Firestore remote source for `pain_entries`.
class PainEntryRemoteSource {
  /// Creates a [PainEntryRemoteSource] scoped to [uid].
  PainEntryRemoteSource({
    required FirestoreRestClient client,
    required String uid,
  }) : _collection = RemoteCollection(
          client: client,
          uid: uid,
          collection: collectionName,
        );

  /// Firestore subcollection name.
  static const String collectionName = 'pain_entries';

  final RemoteCollection _collection;

  /// Converts a local [PainEntry] row into a Firestore-ready map (without local sync fields).
  static Map<String, dynamic> toRemote(PainEntry row) {
    return {
      'id': row.id,
      'userId': row.userId,
      'createdAt': row.createdAt.toUtc(),
      'updatedAt': row.updatedAt.toUtc(),
      'isDeleted': row.isDeleted,
      'bodyArea': row.bodyArea,
      'side': row.side,
      'painLevel': row.painLevel,
      'painType': row.painType,
      'note': row.note,
      'triggers': PainTrigger.decodeJsonList(row.triggersJson),
      'loggedAt': row.loggedAt.toUtc(),
    };
  }

  /// Converts a decoded Firestore document into a [PainEntry] row.
  static PainEntry fromRemote(String docId, Map<String, dynamic> map) {
    final rawTriggers = map['triggers'];
    final parsedTriggers = <String>[];
    if (rawTriggers is List) {
      for (final item in rawTriggers) {
        if (item is! String) continue;
        final trigger = PainTrigger.tryParse(item);
        if (trigger != null && !parsedTriggers.contains(trigger.key)) {
          parsedTriggers.add(trigger.key);
          if (parsedTriggers.length >= PainTrigger.maxPerEntry) break;
        }
      }
    }

    return PainEntry(
      id: (map['id'] as String?) ?? docId,
      userId: map['userId'] as String,
      createdAt: (map['createdAt'] as DateTime).toUtc(),
      updatedAt: (map['updatedAt'] as DateTime).toUtc(),
      isDeleted: (map['isDeleted'] as bool?) ?? false,
      syncStatus: SyncStatus.synced.value,
      syncAttempts: 0,
      lastError: null,
      bodyArea: map['bodyArea'] as String,
      side: map['side'] as String,
      painLevel: map['painLevel'] as int,
      painType: map['painType'] as String,
      note: map['note'] as String?,
      triggersJson: PainTrigger.encodeJsonList(parsedTriggers),
      loggedAt: (map['loggedAt'] as DateTime).toUtc(),
    );
  }

  /// Upserts [row] to Firestore.
  Future<Result<PainEntry>> upsert(PainEntry row) async {
    final res = await _collection.upsert(row.id, toRemote(row));
    return res.flatMap((doc) {
      try {
        return Success(fromRemote(doc.id, doc.data));
      } catch (e, st) {
        return Failure(ErrorMapper.map(e, st));
      }
    });
  }

  /// Lists pain entries changed after [since].
  Future<Result<({List<PainEntry> items, bool hasMore, DateTime? nextSince})>>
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
