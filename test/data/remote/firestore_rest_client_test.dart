import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';
import 'package:suvamove/data/remote/firestore_rest_client.dart';

class _MockAuthDataSource extends Mock implements AuthDataSource {}

typedef _AdapterHandler = Future<ResponseBody> Function(
  RequestOptions options,
);

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this.handler);

  final _AdapterHandler handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      handler(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonBody(Object data, int statusCode) {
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
  });

  test('401 triggers exactly one token refresh and retry, then succeeds',
      () async {
    var tokenCalls = 0;
    var refreshCalls = 0;
    when(() => auth.getIdToken(forceRefresh: false)).thenAnswer((_) async {
      tokenCalls++;
      return 'old-token';
    });
    when(() => auth.getIdToken(forceRefresh: true)).thenAnswer((_) async {
      refreshCalls++;
      return 'fresh-token';
    });

    var attempt = 0;
    final dio = FirestoreRestClient.createDefaultDio();
    dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
      attempt++;
      if (attempt == 1) {
        expect(options.headers['Authorization'], 'Bearer old-token');
        return _jsonBody({'error': 'expired'}, 401);
      }
      expect(options.headers['Authorization'], 'Bearer fresh-token');
      return _jsonBody({'ok': true}, 200);
    });

    final client = FirestoreRestClient(
      authDataSource: auth,
      baseUrl: 'https://example.test',
      dio: dio,
    );

    final result = await client.get('/users/u1/profile/u1');
    expect(result, isA<Success<Map<String, dynamic>>>());
    expect(result.getOrNull(), {'ok': true});
    expect(attempt, 2);
    expect(tokenCalls, 1);
    expect(refreshCalls, 1);
  });

  test('second 401 returns UnauthorizedFailure without infinite retry',
      () async {
    when(() => auth.getIdToken(forceRefresh: false))
        .thenAnswer((_) async => 'old-token');
    when(() => auth.getIdToken(forceRefresh: true))
        .thenAnswer((_) async => 'still-bad-token');

    var attempts = 0;
    final dio = FirestoreRestClient.createDefaultDio();
    dio.httpClientAdapter = _FakeHttpClientAdapter((options) async {
      attempts++;
      return _jsonBody({'error': 'unauthorized'}, 401);
    });

    final client = FirestoreRestClient(
      authDataSource: auth,
      baseUrl: 'https://example.test',
      dio: dio,
    );

    final result = await client.get('/users/u1/profile/u1');
    expect(result, isA<Failure<Map<String, dynamic>>>());
    expect((result as Failure).failure, isA<UnauthorizedFailure>());
    expect(attempts, 2);
  });

  test('maps status codes, timeouts, connection errors, and malformed responses',
      () async {
    when(() => auth.getIdToken(forceRefresh: false))
        .thenAnswer((_) async => 'tok');

    Future<AppFailure> runWithAdapter(_AdapterHandler handler) async {
      final dio = FirestoreRestClient.createDefaultDio();
      dio.httpClientAdapter = _FakeHttpClientAdapter(handler);
      final client = FirestoreRestClient(
        authDataSource: auth,
        baseUrl: 'https://example.test',
        dio: dio,
      );
      final res = await client.get('/test');
      return (res as Failure).failure;
    }

    expect(
      await runWithAdapter((_) async => _jsonBody({}, 403)),
      isA<UnauthorizedFailure>(),
    );
    expect(
      await runWithAdapter((_) async => _jsonBody({}, 404)),
      isA<NotFoundFailure>(),
    );
    expect(
      await runWithAdapter((_) async => _jsonBody({}, 409)),
      isA<ConflictFailure>(),
    );
    expect(
      await runWithAdapter((_) async => _jsonBody({}, 429)),
      isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 429),
    );
    expect(
      await runWithAdapter((_) async => _jsonBody({}, 500)),
      isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 500),
    );
    expect(
      await runWithAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      ),
      isA<TimeoutFailure>(),
    );
    expect(
      await runWithAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
      isA<NetworkFailure>(),
    );
    expect(
      await runWithAdapter(
        (_) async => ResponseBody.fromString('not-json', 200),
      ),
      isA<UnknownFailure>(),
    );
  });
}
