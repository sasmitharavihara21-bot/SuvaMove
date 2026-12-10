import 'dart:io';

import 'package:dio/dio.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:suvamove/core/errors/app_failure.dart';
import 'package:suvamove/core/utils/app_logger.dart';

/// Maps raw exceptions from network, auth, and parsing layers into typed
/// [AppFailure] instances so no raw exception reaches the UI.
abstract final class ErrorMapper {
  /// Converts [error] (and optional [stackTrace]) into an [AppFailure].
  static AppFailure map(Object error, [StackTrace? stackTrace]) {
    if (error is AppFailure) {
      return error;
    }
    if (error is DioException) {
      return _mapDioException(error);
    }
    if (error is FirebaseAuthException) {
      return _mapFirebaseAuthException(error);
    }
    if (error is FormatException) {
      AppLogger.warn('FormatException mapped to UnknownFailure', error);
      return const UnknownFailure(
        message: 'Received an unexpected data format. Please try again.',
      );
    }
    if (error is SocketException) {
      return const NetworkFailure();
    }

    AppLogger.error('Unhandled error mapped to UnknownFailure', error, stackTrace);
    return const UnknownFailure();
  }

  static AppFailure _mapDioException(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const TimeoutFailure();
      case DioExceptionType.connectionError:
        return const NetworkFailure();
      case DioExceptionType.badResponse:
        return _mapStatusCode(error.response?.statusCode);
      case DioExceptionType.cancel:
        return const UnknownFailure(message: 'The request was cancelled.');
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        if (error.error is SocketException) {
          return const NetworkFailure();
        }
        return const UnknownFailure();
    }
  }

  static AppFailure _mapStatusCode(int? statusCode) {
    if (statusCode == 401 || statusCode == 403) {
      return const UnauthorizedFailure();
    }
    if (statusCode == 404) {
      return const NotFoundFailure();
    }
    if (statusCode == 409) {
      return const ConflictFailure();
    }
    if (statusCode == 429) {
      return const ServerFailure(
        statusCode: 429,
        message: 'Too many requests. Please wait a moment and try again.',
      );
    }
    if (statusCode != null && statusCode >= 500) {
      return ServerFailure(statusCode: statusCode);
    }
    if (statusCode != null) {
      return ServerFailure(
        statusCode: statusCode,
        message: 'Something went wrong on our side. Please try again soon.',
      );
    }
    return const ServerFailure();
  }

  static AppFailure _mapFirebaseAuthException(FirebaseAuthException error) {
    switch (error.code) {
      case 'wrong-password':
        return const UnauthorizedFailure(
          message: 'Incorrect password. Please try again.',
        );
      case 'user-not-found':
        return const NotFoundFailure(
          message: 'No account found with that email address.',
        );
      case 'invalid-credential':
        return const UnauthorizedFailure(
          message: 'Invalid email or password. Please try again.',
        );
      case 'email-already-in-use':
        return const ConflictFailure(
          message: 'An account already exists with this email address.',
        );
      case 'weak-password':
        return const ValidationFailure(
          fieldErrors: {
            'password':
                'Password must be at least 8 characters and include a letter and a number.',
          },
          message: 'Please choose a stronger password.',
        );
      case 'network-request-failed':
        return const NetworkFailure();
      case 'too-many-requests':
        return const ServerFailure(
          statusCode: 429,
          message: 'Too many attempts. Please wait a moment and try again.',
        );
      case 'invalid-email':
        return const ValidationFailure(
          fieldErrors: {'email': 'Please enter a valid email address.'},
          message: 'Please enter a valid email address.',
        );
      case 'requires-recent-login':
        return const RequiresRecentLoginFailure();
      default:
        return UnknownFailure(
          message: error.message ?? "Sign-in didn't go through. Please try again.",
        );
    }
  }
}
