import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/errors/error_mapper.dart';

void main() {
  final requestOptions = RequestOptions(path: '/test');

  group('ErrorMapper.map - DioException', () {
    test('maps timeout types to TimeoutFailure', () {
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final error = DioException(requestOptions: requestOptions, type: type);
        expect(ErrorMapper.map(error), isA<TimeoutFailure>());
      }
    });

    test('maps connectionError and SocketException to NetworkFailure', () {
      final connErr = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.connectionError,
      );
      expect(ErrorMapper.map(connErr), isA<NetworkFailure>());

      final socketErr = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.unknown,
        error: const SocketException('Failed host lookup'),
      );
      expect(ErrorMapper.map(socketErr), isA<NetworkFailure>());
    });

    test('maps HTTP status codes to typed failures', () {
      AppFailure mapStatus(int code) {
        return ErrorMapper.map(
          DioException(
            requestOptions: requestOptions,
            type: DioExceptionType.badResponse,
            response: Response<void>(
              requestOptions: requestOptions,
              statusCode: code,
            ),
          ),
        );
      }

      expect(mapStatus(401), isA<UnauthorizedFailure>());
      expect(mapStatus(403), isA<UnauthorizedFailure>());
      expect(mapStatus(404), isA<NotFoundFailure>());
      expect(mapStatus(409), isA<ConflictFailure>());
      expect(
        mapStatus(429),
        isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 429),
      );
      expect(
        mapStatus(503),
        isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 503),
      );
    });

    test('maps cancel to UnknownFailure', () {
      final cancelErr = DioException(
        requestOptions: requestOptions,
        type: DioExceptionType.cancel,
      );
      expect(ErrorMapper.map(cancelErr), isA<UnknownFailure>());
    });
  });

  group('ErrorMapper.map - FirebaseAuthException', () {
    test('maps known auth codes to friendly AppFailure subtypes', () {
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'wrong-password')),
        isA<UnauthorizedFailure>(),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'user-not-found')),
        isA<NotFoundFailure>(),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'invalid-credential')),
        isA<UnauthorizedFailure>(),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'email-already-in-use')),
        isA<ConflictFailure>(),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'weak-password')),
        isA<ValidationFailure>().having(
          (f) => f.fieldErrors.containsKey('password'),
          'has password error',
          isTrue,
        ),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'network-request-failed')),
        isA<NetworkFailure>(),
      );
      expect(
        ErrorMapper.map(FirebaseAuthException(code: 'too-many-requests')),
        isA<ServerFailure>().having((f) => f.statusCode, 'statusCode', 429),
      );
    });
  });

  group('ErrorMapper.map - FormatException and fallback', () {
    test('maps FormatException to UnknownFailure with safe message', () {
      final failure = ErrorMapper.map(const FormatException('bad json'));
      expect(failure, isA<UnknownFailure>());
      expect(failure.message, isNot(contains('bad json')));
    });

    test('passes through existing AppFailure', () {
      const original = ConflictFailure();
      expect(ErrorMapper.map(original), same(original));
    });

    test('maps arbitrary error to UnknownFailure', () {
      expect(ErrorMapper.map(StateError('boom')), isA<UnknownFailure>());
    });
  });
}
