import 'package:flutter/foundation.dart';

/// Lightweight application logger that only emits output in debug mode.
abstract final class AppLogger {
  /// Logs a debug-level message.
  static void debug(String message) {
    if (kDebugMode) {
      debugPrint('[DEBUG] $message');
    }
  }

  /// Logs an informational message.
  static void info(String message) {
    if (kDebugMode) {
      debugPrint('[INFO] $message');
    }
  }

  /// Logs a warning message with an optional [error] object.
  static void warn(String message, [Object? error]) {
    if (kDebugMode) {
      final suffix = error != null ? ' | $error' : '';
      debugPrint('[WARN] $message$suffix');
    }
  }

  /// Logs an error message with optional [error] and [stackTrace].
  static void error(String message, [Object? error, StackTrace? stackTrace]) {
    if (kDebugMode) {
      final suffix = error != null ? ' | $error' : '';
      debugPrint('[ERROR] $message$suffix');
      if (stackTrace != null) {
        debugPrintStack(stackTrace: stackTrace);
      }
    }
  }
}
