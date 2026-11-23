import 'banking_failure.dart';

/// Discriminated union representing either a [Success] value of type [T] or a
/// domain [Failure] carrying a [BankingFailure].
sealed class Result<T> {
  const Result();

  /// Reusable constant success value for operations returning `Result<void>`.
  static const Result<void> voidSuccess = Success<void>(null);

  /// Whether this result holds a [Success] value.
  bool get isSuccess => this is Success<T>;

  /// Whether this result holds a [Failure].
  bool get isFailure => this is Failure<T>;

  /// Returns the wrapped value if [isSuccess], or `null` otherwise.
  T? get valueOrNull => switch (this) {
    Success<T>(:final value) => value,
    Failure<T>() => null,
  };

  /// Returns the wrapped [BankingFailure] if [isFailure], or `null` otherwise.
  BankingFailure? get failureOrNull => switch (this) {
    Success<T>() => null,
    Failure<T>(:final failure) => failure,
  };
}

/// Successful outcome wrapping [value].
final class Success<T> extends Result<T> {
  /// The produced result value.
  final T value;

  const Success(this.value);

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

/// Failed outcome wrapping a typed [BankingFailure].
final class Failure<T> extends Result<T> {
  /// Structured domain failure describing why the operation failed.
  final BankingFailure failure;

  const Failure(this.failure);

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
