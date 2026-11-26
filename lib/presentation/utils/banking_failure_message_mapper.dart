import '../../core/errors/banking_failure.dart';

/// Pure-Dart presentation mapper converting domain [BankingFailure] instances
/// into context-specific user-facing message strings.
///
/// Each screen context uses a standalone exhaustive `switch` expression without
/// wildcard (`_`) fallbacks so adding a new [BankingFailure] subtype triggers a
/// compile-time exhaustiveness error across all four presentation contexts.
final class BankingFailureMessageMapper {
  BankingFailureMessageMapper._();

  /// Shared user-facing message for [StorageFailure] across all screens.
  static const String storageErrorMessage = 'Storage error. Please try again.';

  /// Shared user-facing message for [NetworkFailure] across all screens.
  static const String networkErrorMessage =
      'Network unavailable. Please check your connection and try again.';

  /// Shared user-facing message for [TimeoutFailure] across all screens.
  static const String timeoutErrorMessage =
      'Request timed out. Please try again.';

  /// Maps a [BankingFailure] to a user-facing message for `DashboardScreen`.
  static String forDashboard(BankingFailure failure) {
    return switch (failure) {
      InsufficientFundsFailure() => 'Insufficient balance',
      NotFoundFailure(resource: 'recipient_account') =>
        'Recipient account not found',
      NotFoundFailure() => 'Account not found',
      ConflictFailure(code: 'self_transfer') =>
        'Cannot transfer to the same account',
      ConflictFailure(code: 'account_not_active') => 'Account is not active',
      ConflictFailure(code: 'idempotency_key_reused') =>
        'Duplicate request conflict. Please start a new operation.',
      ValidationFailure(field: 'amount') => 'Enter valid amount',
      ValidationFailure() => 'Enter valid data',
      UnauthenticatedFailure() => 'Session expired. Please log in again.',
      UnauthorizedFailure() => 'Unauthorized operation',
      StorageFailure() => storageErrorMessage,
      NetworkFailure() => networkErrorMessage,
      TimeoutFailure() => timeoutErrorMessage,
      ConflictFailure() ||
      UnexpectedFailure() => 'Operation failed. Please try again.',
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `LoginScreen`.
  ///
  /// Intentionally maps both [UnauthenticatedFailure] and [ValidationFailure]
  /// to the generic `'Invalid email or password'` message to avoid leaking
  /// whether the email or password failed validation.
  static String forLogin(BankingFailure failure) {
    return switch (failure) {
      UnauthenticatedFailure(code: 'email_not_confirmed') =>
        'Please confirm your email before logging in.',
      UnauthenticatedFailure(code: 'session_expired') =>
        'Session expired. Please log in again.',
      UnauthenticatedFailure() ||
      ValidationFailure() => 'Invalid email or password',
      ConflictFailure(code: 'rate_limited') =>
        'Too many attempts. Please wait a moment and try again.',
      StorageFailure() => storageErrorMessage,
      NetworkFailure() => networkErrorMessage,
      TimeoutFailure() => timeoutErrorMessage,
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      ConflictFailure() ||
      UnexpectedFailure() => 'Login failed. Please try again.',
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `RegisterScreen`.
  static String forRegister(BankingFailure failure) {
    return switch (failure) {
      ConflictFailure(code: 'duplicate_email') => 'Email already exists',
      ConflictFailure(code: 'duplicate_username') => 'Username already exists',
      ConflictFailure(code: 'rate_limited') =>
        'Too many attempts. Please wait a moment and try again.',
      ValidationFailure(field: 'email', code: 'empty') =>
        'Email cannot be empty',
      ValidationFailure(field: 'email') => 'Enter a valid email address',
      ValidationFailure(field: 'username', code: 'empty') =>
        'Username cannot be empty',
      ValidationFailure(field: 'username', code: 'too_short') =>
        'Username must be at least 3 characters',
      ValidationFailure(field: 'password', code: 'empty') =>
        'Password cannot be empty',
      ValidationFailure(field: 'password', code: 'too_short') =>
        'Password must be at least 6 characters',
      ValidationFailure(field: 'password', code: 'weak_password') =>
        'Password does not meet security requirements',
      ValidationFailure() => 'Invalid registration details',
      StorageFailure() => storageErrorMessage,
      NetworkFailure() => networkErrorMessage,
      TimeoutFailure() => timeoutErrorMessage,
      ConflictFailure() ||
      UnauthenticatedFailure() ||
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      UnexpectedFailure() => 'Registration failed. Please try again.',
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `SplashScreen`.
  static String forSplash(BankingFailure failure) {
    return switch (failure) {
      StorageFailure() => storageErrorMessage,
      NetworkFailure() => networkErrorMessage,
      TimeoutFailure() => timeoutErrorMessage,
      ValidationFailure() ||
      UnauthenticatedFailure() ||
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      ConflictFailure() ||
      UnexpectedFailure() =>
        'Unable to verify account status. Please try again.',
    };
  }
}
