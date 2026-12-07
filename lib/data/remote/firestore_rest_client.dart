import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';
import 'package:suvamove/core/errors/result.dart';
import 'package:suvamove/core/utils/app_logger.dart';
import 'package:suvamove/data/remote/auth_data_source.dart';

/// HTTP client for the Cloud Firestore REST API built on [Dio].
class FirestoreRestClient {
  /// Creates a [FirestoreRestClient] with 15 s timeouts, auth retry, and logging.
  FirestoreRestClient({
    required this.authDataSource,
    required String baseUrl,
    Dio? dio,
  }) : _dio = dio ?? createDefaultDio(baseUrl: baseUrl) {
    _dio.options.baseUrl = baseUrl;
    _dio.options.connectTimeout = defaultTimeout;
    _dio.options.receiveTimeout = defaultTimeout;
    _dio.options.sendTimeout = defaultTimeout;

    _dio.interceptors.addAll([
      _AuthInterceptor(authDataSource: authDataSource, dio: _dio),
      _ApiLoggerInterceptor(),
    ]);
  }

  /// Mandatory 15-second timeout for all Firestore REST requests.
  static const Duration defaultTimeout = Duration(seconds: 15);

  /// Builds the Firestore REST base URL for [projectId].
  static String buildBaseUrl(String projectId) =>
      'https://firestore.googleapis.com/v1/projects/$projectId/databases/(default)/documents';

  /// Creates a configured [Dio] instance with 15 s timeouts.
  static Dio createDefaultDio({String? baseUrl}) {
    return Dio(
      BaseOptions(
        baseUrl: baseUrl ?? '',
        connectTimeout: defaultTimeout,
        receiveTimeout: defaultTimeout,
        sendTimeout: defaultTimeout,
        headers: const {'Content-Type': 'application/json'},
      ),
    );
  }

  /// Authentication data source used to attach and refresh bearer tokens.
  final AuthDataSource authDataSource;
  final Dio _dio;

  /// Sends a GET request expecting a JSON map response.
  Future<Result<Map<String, dynamic>>> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    return _executeMap(
      () => _dio.get<dynamic>(path, queryParameters: queryParameters),
    );
  }

  /// Sends a POST request expecting a JSON map response.
  Future<Result<Map<String, dynamic>>> postMap(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    return _executeMap(
      () => _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      ),
    );
  }

  /// Sends a POST request expecting a JSON list response (e.g. `:runQuery`).
  Future<Result<List<dynamic>>> postList(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    try {
      final response = await _dio.post<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      );
      final body = response.data;
      if (body is List<dynamic>) {
        return Success(body);
      }
      return const Failure(
        UnknownFailure(message: 'Received an unexpected server response.'),
      );
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  /// Sends a PATCH request expecting a JSON map response.
  Future<Result<Map<String, dynamic>>> patch(
    String path, {
    Object? data,
    Map<String, dynamic>? queryParameters,
  }) async {
    return _executeMap(
      () => _dio.patch<dynamic>(
        path,
        data: data,
        queryParameters: queryParameters,
      ),
    );
  }

  /// Sends a DELETE request.
  Future<Result<void>> delete(String path) async {
    try {
      await _dio.delete<dynamic>(path);
      return const Success(null);
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }

  Future<Result<Map<String, dynamic>>> _executeMap(
    Future<Response<dynamic>> Function() request,
  ) async {
    try {
      final response = await request();
      final body = response.data;
      if (body is Map<String, dynamic>) {
        return Success(body);
      }
      return const Failure(
        UnknownFailure(message: 'Received an unexpected server response.'),
      );
    } catch (error, stackTrace) {
      return Failure(ErrorMapper.map(error, stackTrace));
    }
  }
}

class _AuthInterceptor extends Interceptor {
  _AuthInterceptor({
    required this.authDataSource,
    required this.dio,
  });

  static const String _retriedKey = '_retriedAuth';

  final AuthDataSource authDataSource;
  final Dio dio;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      if (!options.headers.containsKey('Authorization')) {
        final token = await authDataSource.getIdToken();
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
      }
      handler.next(options);
    } catch (error, stackTrace) {
      handler.reject(
        DioException(
          requestOptions: options,
          error: error,
          stackTrace: stackTrace,
        ),
      );
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;
    if (err.response?.statusCode == 401 && !alreadyRetried) {
      try {
        final refreshed = await authDataSource.getIdToken(forceRefresh: true);
        if (refreshed != null && refreshed.isNotEmpty) {
          final options = err.requestOptions;
          options.extra[_retriedKey] = true;
          options.headers['Authorization'] = 'Bearer $refreshed';
          final retryResponse = await dio.fetch<dynamic>(options);
          handler.resolve(retryResponse);
          return;
        }
      } on DioException catch (retryError) {
        handler.next(retryError);
        return;
      } catch (_) {
        // Fall through to surface the original 401 error.
      }
    }
    handler.next(err);
  }
}

class _ApiLoggerInterceptor extends Interceptor {
  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    if (kDebugMode) {
      AppLogger.debug(
        'HTTP ${response.requestOptions.method} '
        '${response.requestOptions.path} -> ${response.statusCode}',
      );
    }
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    if (kDebugMode) {
      AppLogger.warn(
        'HTTP ${err.requestOptions.method} '
        '${err.requestOptions.path} -> ${err.response?.statusCode ?? err.type.name}',
      );
    }
    handler.next(err);
  }
}
