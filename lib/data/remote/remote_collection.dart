import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/firestore_value_codec.dart';

/// Decoded Firestore document with its trailing [id] and field [data].
class RemoteDocument {
  /// Creates a [RemoteDocument].
  const RemoteDocument({required this.id, required this.data});

  /// Document ID within its collection.
  final String id;

  /// Decoded Dart field map.
  final Map<String, dynamic> data;
}

/// Paginated result returned by [RemoteCollection.listChangedSince].
class RemotePage {
  /// Creates a [RemotePage].
  const RemotePage({
    required this.documents,
    required this.hasMore,
    this.nextSince,
  });

  /// Decoded documents in this page.
  final List<RemoteDocument> documents;

  /// Whether additional pages may be available.
  final bool hasMore;

  /// Cursor timestamp to pass as `since` for the next page.
  final DateTime? nextSince;
}

/// Generic REST wrapper for a user-scoped Firestore subcollection
/// (`users/{uid}/{collection}`).
class RemoteCollection {
  /// Creates a [RemoteCollection].
  const RemoteCollection({
    required this.client,
    required this.uid,
    required this.collection,
  });

  /// Underlying Firestore REST client.
  final FirestoreRestClient client;

  /// Owning Firebase Auth UID.
  final String uid;

  /// Firestore subcollection name.
  final String collection;

  String get _collectionPath => '/users/$uid/$collection';
  String _docPath(String docId) => '/users/$uid/$collection/$docId';

  /// Creates a new document using `POST ...?documentId={docId}`.
  Future<Result<RemoteDocument>> create(
    String docId,
    Map<String, dynamic> data,
  ) async {
    final result = await client.postMap(
      _collectionPath,
      queryParameters: {'documentId': docId},
      data: FirestoreValueCodec.encodeFields(data),
    );
    return _decodeSingleResult(result);
  }

  /// Creates or updates a document using `PATCH .../{docId}` with `updateMask`.
  Future<Result<RemoteDocument>> upsert(
    String docId,
    Map<String, dynamic> data,
  ) async {
    final fieldPaths = data.keys.toList();
    final result = await client.patch(
      _docPath(docId),
      queryParameters: {'updateMask.fieldPaths': fieldPaths},
      data: FirestoreValueCodec.encodeFields(data),
    );
    return _decodeSingleResult(result);
  }

  /// Fetches a single document using `GET .../{docId}`.
  Future<Result<RemoteDocument>> get(String docId) async {
    final result = await client.get(_docPath(docId));
    return _decodeSingleResult(result);
  }

  /// Queries documents modified after [since] using `POST .../users/{uid}:runQuery`.
  Future<Result<RemotePage>> listChangedSince(
    DateTime? since, {
    int pageSize = 100,
  }) async {
    final query = <String, dynamic>{
      'from': [
        {'collectionId': collection},
      ],
      if (since != null)
        'where': {
          'fieldFilter': {
            'field': {'fieldPath': 'updatedAt'},
            'op': 'GREATER_THAN',
            'value': {'timestampValue': since.toUtc().toIso8601String()},
          },
        },
      'orderBy': [
        {
          'field': {'fieldPath': 'updatedAt'},
          'direction': 'ASCENDING',
        },
      ],
      'limit': pageSize,
    };

    final result = await client.postList(
      '/users/$uid:runQuery',
      data: {'structuredQuery': query},
    );

    return result.flatMap((items) {
      try {
        final docs = <RemoteDocument>[];
        for (final item in items) {
          if (item is Map<String, dynamic>) {
            final doc = item['document'];
            if (doc is Map<String, dynamic>) {
              final name = doc['name'] as String? ?? '';
              docs.add(
                RemoteDocument(
                  id: FirestoreValueCodec.extractDocumentId(name),
                  data: FirestoreValueCodec.decodeFields(doc),
                ),
              );
            }
          }
        }

        final hasMore = docs.length >= pageSize;
        DateTime? nextSince;
        if (docs.isNotEmpty) {
          final lastUpdated = docs.last.data['updatedAt'];
          if (lastUpdated is DateTime) {
            nextSince = lastUpdated;
          }
        }
        return Success(
          RemotePage(
            documents: docs,
            hasMore: hasMore,
            nextSince: nextSince,
          ),
        );
      } catch (error, stackTrace) {
        return Failure(ErrorMapper.map(error, stackTrace));
      }
    });
  }

  /// Permanently deletes a document using `DELETE .../{docId}`.
  Future<Result<void>> delete(String docId) => client.delete(_docPath(docId));

  /// Permanently deletes all documents in this collection (used for account wipe).
  Future<Result<int>> deleteAll() async {
    var deleted = 0;
    DateTime? cursor;
    while (true) {
      final pageResult = await listChangedSince(cursor);
      if (pageResult is Failure<RemotePage>) {
        return Failure(pageResult.failure);
      }
      final page = (pageResult as Success<RemotePage>).value;
      if (page.documents.isEmpty) {
        break;
      }
      for (final doc in page.documents) {
        final delResult = await delete(doc.id);
        if (delResult is Failure<void>) {
          return Failure(delResult.failure);
        }
        deleted++;
      }
      if (!page.hasMore || page.nextSince == null) {
        break;
      }
      cursor = page.nextSince;
    }
    return Success(deleted);
  }

  Result<RemoteDocument> _decodeSingleResult(
    Result<Map<String, dynamic>> rawResult,
  ) {
    return rawResult.flatMap((json) {
      try {
        final name = json['name'] as String? ?? '';
        return Success(
          RemoteDocument(
            id: FirestoreValueCodec.extractDocumentId(name),
            data: FirestoreValueCodec.decodeFields(json),
          ),
        );
      } catch (error, stackTrace) {
        return Failure(ErrorMapper.map(error, stackTrace));
      }
    });
  }
}
