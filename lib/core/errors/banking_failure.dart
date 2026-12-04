import '../domain/money.dart';

/// Base sealed hierarchy representing domain-level banking failures without
/// coupling to Flutter UI widgets or localized display strings.
sealed class BankingFailure {
  const BankingFailure();
}

/// Indicates that caller-supplied input failed domain validation.
final class ValidationFailure extends BankingFailure {
  /// Logical field name associated with the validation error.
  final String field;

  /// Machine-readable reason code (for example, `'empty'`, `'non_positive'`).
  final String code;

  const ValidationFailure({required this.field, required this.code});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ValidationFailure &&
            other.field == field &&
            other.code == code);
  }

  @override
  int get hashCode => Object.hash(field, code);

  @override
  String toString() => 'ValidationFailure(field: $field, code: $code)';
}

/// Indicates that the operation requires an active authenticated session.
final class UnauthenticatedFailure extends BankingFailure {
  /// Machine-readable reason code (for example, `'session_missing'`).
  final String code;

  const UnauthenticatedFailure({this.code = 'unauthenticated'});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UnauthenticatedFailure && other.code == code);
  }

  @override
  int get hashCode => code.hashCode;

  @override
  String toString() => 'UnauthenticatedFailure(code: $code)';
}

/// Indicates that the authenticated identity lacks permission for the target.
final class UnauthorizedFailure extends BankingFailure {
  /// Optional logical resource name (for example, `'account'`).
  final String? resource;

  /// Optional attempted action (for example, `'transfer'`).
  final String? action;

  const UnauthorizedFailure({this.resource, this.action});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UnauthorizedFailure &&
            other.resource == resource &&
            other.action == action);
  }

  @override
  int get hashCode => Object.hash(resource, action);

  @override
  String toString() =>
      'UnauthorizedFailure(resource: $resource, action: $action)';
}

/// Indicates that a requested domain resource does not exist.
final class NotFoundFailure extends BankingFailure {
  /// Logical resource kind (for example, `'account'`, `'recipient'`, `'user'`).
  final String resource;

  /// Optional resource identifier or lookup key.
  final String? identifier;

  const NotFoundFailure({required this.resource, this.identifier});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is NotFoundFailure &&
            other.resource == resource &&
            other.identifier == identifier);
  }

  @override
  int get hashCode => Object.hash(resource, identifier);

  @override
  String toString() =>
      'NotFoundFailure(resource: $resource, identifier: $identifier)';
}

/// Indicates that an account lacks enough balance to complete a debit.
final class InsufficientFundsFailure extends BankingFailure {
  /// Requested debit amount.
  final Money requiredAmount;

  /// Current available balance at rejection time.
  final Money availableAmount;

  const InsufficientFundsFailure({
    required this.requiredAmount,
    required this.availableAmount,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is InsufficientFundsFailure &&
            other.requiredAmount == requiredAmount &&
            other.availableAmount == availableAmount);
  }

  @override
  int get hashCode => Object.hash(requiredAmount, availableAmount);

  @override
  String toString() =>
      'InsufficientFundsFailure(requiredAmount: $requiredAmount, '
      'availableAmount: $availableAmount)';
}

/// Indicates a state conflict such as duplicate username or self-transfer.
final class ConflictFailure extends BankingFailure {
  /// Logical resource kind involved in the conflict.
  final String resource;

  /// Machine-readable conflict code (for example, `'duplicate_username'`).
  final String code;

  const ConflictFailure({required this.resource, required this.code});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is ConflictFailure &&
            other.resource == resource &&
            other.code == code);
  }

  @override
  int get hashCode => Object.hash(resource, code);

  @override
  String toString() => 'ConflictFailure(resource: $resource, code: $code)';
}

/// Indicates a persistence read/write/serialization failure.
final class StorageFailure extends BankingFailure {
  /// Operation being attempted when storage failed.
  final String operation;

  /// Optional underlying cause object for diagnostics.
  final Object? cause;

  const StorageFailure({required this.operation, this.cause});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is StorageFailure &&
            other.operation == operation &&
            other.cause == cause);
  }

  @override
  int get hashCode => Object.hash(operation, cause);

  @override
  String toString() => 'StorageFailure(operation: $operation, cause: $cause)';
}

/// Indicates a network connectivity failure before a remote request completed.
final class NetworkFailure extends BankingFailure {
  /// Stable machine-readable failure code.
  final String code;

  /// Optional underlying cause object for diagnostics only (never exposed in UI).
  final Object? cause;

  const NetworkFailure({this.code = 'network_unavailable', this.cause});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is NetworkFailure && other.code == code && other.cause == cause);
  }

  @override
  int get hashCode => Object.hash(code, cause);

  @override
  String toString() => 'NetworkFailure(code: $code, cause: $cause)';
}

/// Indicates that a remote request exceeded its allowed timeout.
final class TimeoutFailure extends BankingFailure {
  /// Optional logical operation name that timed out.
  final String? operation;

  /// Optional underlying cause object for diagnostics only (never exposed in UI).
  final Object? cause;

  const TimeoutFailure({this.operation, this.cause});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TimeoutFailure &&
            other.operation == operation &&
            other.cause == cause);
  }

  @override
  int get hashCode => Object.hash(operation, cause);

  @override
  String toString() => 'TimeoutFailure(operation: $operation, cause: $cause)';
}

/// Fallback failure capturing unexpected errors at infrastructure boundaries.
final class UnexpectedFailure extends BankingFailure {
  /// Optional underlying error/exception object.
  final Object? cause;

  /// Optional captured stack trace.
  final StackTrace? stackTrace;

  const UnexpectedFailure({this.cause, this.stackTrace});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is UnexpectedFailure &&
            other.cause == cause &&
            other.stackTrace == stackTrace);
  }

  @override
  int get hashCode => Object.hash(cause, stackTrace);

  @override
  String toString() => 'UnexpectedFailure(cause: $cause)';
}
