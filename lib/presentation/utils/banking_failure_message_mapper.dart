import 'dart:ui' show Locale;

import '../../core/errors/banking_failure.dart';
import '../../l10n/generated/app_localizations.dart';

/// Pure-Dart presentation mapper converting domain [BankingFailure] instances
/// into context-specific user-facing message strings.
///
/// Each screen context uses a standalone exhaustive `switch` expression without
/// wildcard (`_`) fallbacks so adding a new [BankingFailure] subtype triggers a
/// compile-time exhaustiveness error across all four presentation contexts.
final class BankingFailureMessageMapper {
  BankingFailureMessageMapper._();

  static final AppLocalizations _defaultL10n = lookupAppLocalizations(
    const Locale('en'),
  );

  /// Shared user-facing message for [StorageFailure] across all screens.
  static const String storageErrorMessage = 'Storage error. Please try again.';

  /// Shared user-facing message for [NetworkFailure] across all screens.
  static const String networkErrorMessage =
      'Network unavailable. Please check your connection and try again.';

  /// Shared user-facing message for [TimeoutFailure] across all screens.
  static const String timeoutErrorMessage =
      'Request timed out. Please try again.';

  /// Maps a [BankingFailure] to a user-facing message for `DashboardScreen`.
  static String forDashboard(BankingFailure failure, {AppLocalizations? l10n}) {
    final loc = l10n ?? _defaultL10n;
    return switch (failure) {
      InsufficientFundsFailure() => loc.errorInsufficientBalance,
      NotFoundFailure(resource: 'recipient_account') =>
        loc.errorRecipientNotFound,
      NotFoundFailure(resource: 'virtual_card') => loc.errorCardNotFound,
      NotFoundFailure() => loc.errorAccountNotFound,
      ConflictFailure(code: 'self_transfer') => loc.errorSelfTransfer,
      ConflictFailure(code: 'account_not_active') => loc.errorAccountNotActive,
      ConflictFailure(code: 'virtual_card_closed') => loc.errorCardClosed,
      ConflictFailure(code: 'custom_card_limit_reached') =>
        loc.maxCustomCardsReached,
      ConflictFailure(code: 'idempotency_key_reused') =>
        loc.errorDuplicateRequest,
      ValidationFailure(field: 'amount') => loc.errorEnterValidAmount,
      ValidationFailure(field: 'cardholderName') =>
        loc.errorCardholderNameInvalid,
      ValidationFailure() => loc.errorEnterValidData,
      UnauthenticatedFailure() => loc.errorSessionExpired,
      UnauthorizedFailure() => loc.errorUnauthorized,
      StorageFailure() => loc.errorStorage,
      NetworkFailure() => loc.errorNetwork,
      TimeoutFailure() => loc.errorTimeout,
      ConflictFailure() || UnexpectedFailure() => loc.errorOperationFailed,
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `LoginScreen`.
  ///
  /// Intentionally maps both [UnauthenticatedFailure] and [ValidationFailure]
  /// to the generic invalid-credentials message to avoid leaking whether the
  /// email or password failed validation.
  static String forLogin(BankingFailure failure, {AppLocalizations? l10n}) {
    final loc = l10n ?? _defaultL10n;
    return switch (failure) {
      UnauthenticatedFailure(code: 'email_not_confirmed') =>
        loc.errorEmailNotConfirmed,
      UnauthenticatedFailure(code: 'session_expired') =>
        loc.errorSessionExpired,
      UnauthenticatedFailure() ||
      ValidationFailure() => loc.errorInvalidCredentials,
      ConflictFailure(code: 'rate_limited') => loc.errorRateLimited,
      StorageFailure() => loc.errorStorage,
      NetworkFailure() => loc.errorNetwork,
      TimeoutFailure() => loc.errorTimeout,
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      ConflictFailure() ||
      UnexpectedFailure() => loc.errorLoginFailed,
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `RegisterScreen`.
  static String forRegister(BankingFailure failure, {AppLocalizations? l10n}) {
    final loc = l10n ?? _defaultL10n;
    return switch (failure) {
      ConflictFailure(code: 'duplicate_email') => loc.errorDuplicateEmail,
      ConflictFailure(code: 'duplicate_username') => loc.errorDuplicateUsername,
      ConflictFailure(code: 'rate_limited') => loc.errorRateLimited,
      ValidationFailure(field: 'email', code: 'empty') => loc.errorEmailEmpty,
      ValidationFailure(field: 'email') => loc.errorEmailInvalid,
      ValidationFailure(field: 'username', code: 'empty') =>
        loc.errorUsernameEmpty,
      ValidationFailure(field: 'username', code: 'too_short') =>
        loc.errorUsernameTooShort,
      ValidationFailure(field: 'password', code: 'empty') =>
        loc.errorPasswordEmpty,
      ValidationFailure(field: 'password', code: 'too_short') =>
        loc.errorPasswordTooShort,
      ValidationFailure(field: 'password', code: 'weak_password') =>
        loc.errorPasswordWeak,
      ValidationFailure() => loc.errorInvalidRegistrationDetails,
      StorageFailure() => loc.errorStorage,
      NetworkFailure() => loc.errorNetwork,
      TimeoutFailure() => loc.errorTimeout,
      ConflictFailure() ||
      UnauthenticatedFailure() ||
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      UnexpectedFailure() => loc.errorRegistrationFailed,
    };
  }

  /// Maps a [BankingFailure] to a user-facing message for `SplashScreen`.
  static String forSplash(BankingFailure failure, {AppLocalizations? l10n}) {
    final loc = l10n ?? _defaultL10n;
    return switch (failure) {
      StorageFailure() => loc.errorStorage,
      NetworkFailure() => loc.errorNetwork,
      TimeoutFailure() => loc.errorTimeout,
      ValidationFailure() ||
      UnauthenticatedFailure() ||
      UnauthorizedFailure() ||
      NotFoundFailure() ||
      InsufficientFundsFailure() ||
      ConflictFailure() ||
      UnexpectedFailure() => loc.errorSplashVerifyFailed,
    };
  }
}
