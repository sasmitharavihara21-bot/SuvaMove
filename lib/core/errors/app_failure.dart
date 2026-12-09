/// Base class for all typed, user-safe failures in SuvaMove.
sealed class AppFailure {
  /// Creates an [AppFailure] with a user-friendly [message].
  const AppFailure({required this.message});

  /// A user-friendly description of the failure safe for display in the UI.
  final String message;

  @override
  String toString() => '$runtimeType(message: $message)';
}

/// Failure caused by missing or dropped network connectivity.
final class NetworkFailure extends AppFailure {
  /// Creates a [NetworkFailure].
  const NetworkFailure({
    super.message =
        'No internet connection. Please check your network and try again.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NetworkFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Failure caused by an operation exceeding its time limit.
final class TimeoutFailure extends AppFailure {
  /// Creates a [TimeoutFailure].
  const TimeoutFailure({
    super.message = 'The request timed out. Please try again.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TimeoutFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Failure caused by missing, invalid, or expired authentication credentials.
final class UnauthorizedFailure extends AppFailure {
  /// Creates an [UnauthorizedFailure].
  const UnauthorizedFailure({
    super.message =
        'Your session has expired or you are not authorized. Please sign in again.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UnauthorizedFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Failure caused by a requested resource not existing.
final class NotFoundFailure extends AppFailure {
  /// Creates a [NotFoundFailure].
  const NotFoundFailure({
    super.message = 'The requested item could not be found.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is NotFoundFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Failure caused by invalid user or domain input, keyed by field name.
final class ValidationFailure extends AppFailure {
  /// Creates a [ValidationFailure] carrying [fieldErrors].
  const ValidationFailure({
    required this.fieldErrors,
    super.message = 'Please check the highlighted fields and try again.',
  });

  /// Map of field names to validation error messages.
  final Map<String, String> fieldErrors;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! ValidationFailure || other.message != message) return false;
    if (other.fieldErrors.length != fieldErrors.length) return false;
    for (final entry in fieldErrors.entries) {
      if (other.fieldErrors[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        message,
        Object.hashAll(
          fieldErrors.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}

/// Failure caused by a data conflict such as a duplicate record or version mismatch.
final class ConflictFailure extends AppFailure {
  /// Creates a [ConflictFailure].
  const ConflictFailure({
    super.message =
        'This data conflicts with an existing record. Please refresh and try again.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConflictFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Failure returned by a remote server (for example HTTP 429 or 5xx).
final class ServerFailure extends AppFailure {
  /// Creates a [ServerFailure] with an optional HTTP [statusCode].
  const ServerFailure({
    this.statusCode,
    super.message = 'A server error occurred. Please try again later.',
  });

  /// HTTP status code returned by the server, if available.
  final int? statusCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServerFailure &&
          other.statusCode == statusCode &&
          other.message == message);

  @override
  int get hashCode => Object.hash(statusCode, message);
}

/// Failure indicating Firebase requires recent authentication for a sensitive
/// operation such as permanently deleting an account.
final class RequiresRecentLoginFailure extends AppFailure {
  /// Creates a [RequiresRecentLoginFailure].
  const RequiresRecentLoginFailure({
    super.message =
        'For your security, please enter your password to confirm account deletion.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is RequiresRecentLoginFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}

/// Fallback failure for unexpected errors that do not match a specific type.
final class UnknownFailure extends AppFailure {
  /// Creates an [UnknownFailure].
  const UnknownFailure({
    super.message = 'Something went wrong. Please try again.',
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is UnknownFailure && other.message == message);

  @override
  int get hashCode => message.hashCode;
}
