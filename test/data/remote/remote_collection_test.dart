import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';
import 'package:suvamove/data/remote/remote_collection.dart';

class _MockAuthDataSource extends Mock implements AuthDataSource {}

class _RecordingAdapter implements HttpClientAdapter {
  _RecordingAdapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Object data, [int statusCode = 200]) {
  return ResponseBody.fromString(
    jsonEncode(data),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  late _MockAuthDataSource auth;

  setUp(() {
    auth = _MockAuthDataSource();
    when(() => auth.getIdToken(forceRefresh: false))
        .thenAnswer((_) async => 'tok');
  });

  test('create, upsert, get, delete use expected HTTP verbs, paths, and masks',
      () async {
    final adapter = _RecordingAdapter((options) async {
      if (options.method == 'DELETE') {
        return _jsonBody({});
      }
      return _jsonBody({
        'name':
            'projects/suvamove/databases/(default)/documents/users/u1/pain_entries/p1',
        'fields': {
          'painLevel': {'integerValue': '5'},
        },
      });
    });

    final dio = FirestoreRestClient.createDefaultDio();
    dio.httpClientAdapter = adapter;
    final client = FirestoreRestClient(
      authDataSource: auth,
      baseUrl: 'https://firestore.googleapis.com/v1/projects/suvamove/databases/(default)/documents',
      dio: dio,
    );
    final col = RemoteCollection(
      client: client,
      uid: 'u1',
      collection: 'pain_entries',
    );

    final created = await col.create('p1', {'painLevel': 5});
    expect(created, isA<Success<RemoteDocument>>());
    expect(adapter.requests.last.method, 'POST');
    expect(adapter.requests.last.path, '/users/u1/pain_entries');
    expect(adapter.requests.last.queryParameters['documentId'], 'p1');

    final upserted = await col.upsert('p1', {'painLevel': 5, 'note': 'tight'});
    expect(upserted, isA<Success<RemoteDocument>>());
    expect(adapter.requests.last.method, 'PATCH');
    expect(adapter.requests.last.path, '/users/u1/pain_entries/p1');
    expect(
      adapter.requests.last.queryParameters['updateMask.fieldPaths'],
      ['painLevel', 'note'],
    );

    final fetched = await col.get('p1');
    expect(fetched.getOrNull()?.id, 'p1');
    expect(adapter.requests.last.method, 'GET');
    expect(adapter.requests.last.path, '/users/u1/pain_entries/p1');

    final deleted = await col.delete('p1');
    expect(deleted, isA<Success<void>>());
    expect(adapter.requests.last.method, 'DELETE');
    expect(adapter.requests.last.path, '/users/u1/pain_entries/p1');
  });

  test('listChangedSince sends structuredQuery and supports pagination',
      () async {
    final t1 = DateTime.utc(2026, 1, 1, 10, 0);
    final t2 = DateTime.utc(2026, 1, 1, 11, 0);
    final adapter = _RecordingAdapter((options) async {
      final body = options.data as Map<String, dynamic>;
      final sq = body['structuredQuery'] as Map<String, dynamic>;
      if (sq['where'] == null) {
        return _jsonBody([
          {
            'document': {
              'name': '.../pain_entries/p1',
              'fields': {
                'updatedAt': {'timestampValue': t1.toIso8601String()},
              },
            },
          },
          {
            'document': {
              'name': '.../pain_entries/p2',
              'fields': {
                'updatedAt': {'timestampValue': t2.toIso8601String()},
              },
            },
          },
        ]);
      }
      return _jsonBody([
        {'readTime': t2.toIso8601String()},
      ]);
    });

    final dio = FirestoreRestClient.createDefaultDio();
    dio.httpClientAdapter = adapter;
    final client = FirestoreRestClient(
      authDataSource: auth,
      baseUrl: 'https://example.test',
      dio: dio,
    );
    final col = RemoteCollection(
      client: client,
      uid: 'u1',
      collection: 'pain_entries',
    );

    final page1 = (await col.listChangedSince(null, pageSize: 2)).getOrNull()!;
    expect(page1.documents.map((d) => d.id), ['p1', 'p2']);
    expect(page1.hasMore, isTrue);
    expect(page1.nextSince, t2);
    expect(adapter.requests.last.method, 'POST');
    expect(adapter.requests.last.path, '/users/u1:runQuery');

    final page2 = (await col.listChangedSince(page1.nextSince, pageSize: 2))
        .getOrNull()!;
    expect(page2.documents, isEmpty);
    expect(page2.hasMore, isFalse);
  });
}
