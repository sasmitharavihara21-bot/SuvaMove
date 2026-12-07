import 'package:suvamove/core/errors/app_failure.dart';

/// Represents the outcome of an operation that can either succeed with a
/// value of type [T] or fail with a typed [AppFailure].
sealed class Result<T> {
  /// Creates a [Result].
  const Result();

  /// Returns `true` if this result is a [Success].
  bool get isSuccess => this is Success<T>;

  /// Returns `true` if this result is a [Failure].
  bool get isFailure => this is Failure<T>;

  /// Returns the success value if this is a [Success], or `null` otherwise.
  T? getOrNull() {
    return switch (this) {
      Success<T>(:final value) => value,
      Failure<T>() => null,
    };
  }

  /// Transforms the success value using [transform], preserving any [Failure].
  Result<R> map<R>(R Function(T value) transform) {
    return switch (this) {
      Success<T>(:final value) => Success<R>(transform(value)),
      Failure<T>(:final failure) => Failure<R>(failure),
    };
  }

  /// Chains another [Result]-returning operation on a [Success] value.
  Result<R> flatMap<R>(Result<R> Function(T value) transform) {
    return switch (this) {
      Success<T>(:final value) => transform(value),
      Failure<T>(:final failure) => Failure<R>(failure),
    };
  }

  /// Reduces this [Result] into a single value by handling both branches.
  R fold<R>({
    required R Function(T value) onSuccess,
    required R Function(AppFailure failure) onFailure,
  }) {
    return switch (this) {
      Success<T>(:final value) => onSuccess(value),
      Failure<T>(:final failure) => onFailure(failure),
    };
  }
}

/// Successful outcome wrapping [value].
final class Success<T> extends Result<T> {
  /// Creates a [Success] containing [value].
  const Success(this.value);

  /// The value produced by the operation.
  final T value;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Success<T> && other.value == value);
  }

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'Success($value)';
}

/// Failed outcome wrapping a typed [AppFailure].
final class Failure<T> extends Result<T> {
  /// Creates a [Failure] containing [failure].
  const Failure(this.failure);

  /// The typed failure describing why the operation failed.
  final AppFailure failure;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Failure<T> && other.failure == failure);
  }

  @override
  int get hashCode => failure.hashCode;

  @override
  String toString() => 'Failure($failure)';
}
