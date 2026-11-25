import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/banking_failure.dart';

/// Maps Supabase Auth and transport exceptions to domain [BankingFailure]
/// instances without leaking sensitive credentials, tokens, or raw server
/// payloads.
final class SupabaseErrorMapper {
  SupabaseErrorMapper._();

  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._-]+',
    caseSensitive: false,
  );
  static final RegExp _supabaseKeyPattern = RegExp(
    r'sb_(?:secret|publishable)_[A-Za-z0-9_-]+',
    caseSensitive: false,
  );
  static final RegExp _sensitiveParamPattern = RegExp(
    r'(password|access_token|refresh_token|apikey|api_key)(?:\s*[:=]\s*|%3D|%3A)([^\s,;&]+)',
    caseSensitive: false,
  );

  /// Converts an exception thrown during Supabase Auth operations into a
  /// structured [BankingFailure].
  static BankingFailure mapAuthError(
    Object error,
    StackTrace stackTrace, {
    String operation = 'auth',
  }) {
    if (error is TimeoutException) {
      return TimeoutFailure(
        operation: operation,
        cause: _redactSensitiveText(error.message ?? 'Request timed out'),
      );
    }

    if (_isNetworkTransportException(error)) {
      return NetworkFailure(cause: _redactSensitiveText(error.toString()));
    }

    if (error is AuthRetryableFetchException) {
      return NetworkFailure(cause: _redactSensitiveText(error.message));
    }

    if (error is AuthSessionMissingException ||
        error is AuthInvalidJwtException) {
      return const UnauthenticatedFailure(code: 'session_expired');
    }

    if (error is AuthWeakPasswordException) {
      return const ValidationFailure(field: 'password', code: 'weak_password');
    }

    if (error is AuthUnknownException) {
      final original = error.originalError;
      if (original is TimeoutException) {
        return TimeoutFailure(
          operation: operation,
          cause: _redactSensitiveText(original.message ?? 'Request timed out'),
        );
      }
      if (_isNetworkTransportException(original)) {
        return NetworkFailure(cause: _redactSensitiveText(original.toString()));
      }
      return UnexpectedFailure(
        cause: _redactSensitiveText(error.message),
        stackTrace: stackTrace,
      );
    }

    if (error is AuthException) {
      return _mapAuthException(error, stackTrace);
    }

    return UnexpectedFailure(
      cause: _redactSensitiveText(error.toString()),
      stackTrace: stackTrace,
    );
  }

  /// Converts an exception thrown during Supabase PostgREST / PostgreSQL RPC
  /// operations into a structured [BankingFailure] without exposing raw SQL
  /// payloads, tokens, or credentials.
  static BankingFailure mapDatabaseError(
    Object error,
    StackTrace stackTrace, {
    String operation = 'database',
  }) {
    if (error is TimeoutException) {
      return TimeoutFailure(
        operation: operation,
        cause: _redactSensitiveText(error.message ?? 'Request timed out'),
      );
    }

    if (_isNetworkTransportException(error)) {
      return NetworkFailure(cause: _redactSensitiveText(error.toString()));
    }

    if (error is AuthException) {
      return mapAuthError(error, stackTrace, operation: operation);
    }

    if (error is PostgrestException) {
      return _mapPostgrestException(error, stackTrace, operation: operation);
    }

    return UnexpectedFailure(
      cause: _redactSensitiveText(error.toString()),
      stackTrace: stackTrace,
    );
  }

  static BankingFailure _mapPostgrestException(
    PostgrestException error,
    StackTrace stackTrace, {
    required String operation,
  }) {
    final code = error.code?.trim().toUpperCase();
    final detailsText = error.details?.toString().trim().toLowerCase() ?? '';

    switch (code) {
      // PostgreSQL SQLSTATE 28000: invalid_authorization_specification (NULL auth.uid()).
      case '28000':
        return const UnauthenticatedFailure(code: 'session_expired');

      // PostgreSQL SQLSTATE P0002: no_data_found (e.g. missing profile on provisioning).
      case 'P0002':
        return const NotFoundFailure(resource: 'profile');

      // PostgreSQL SQLSTATE 22023: invalid_parameter_value (e.g. unsupported currency).
      case '22023':
        return const ValidationFailure(field: 'currencyCode', code: 'invalid');

      // PostgreSQL SQLSTATE 42501: insufficient_privilege / RLS write denial.
      case '42501':
        return UnauthorizedFailure(resource: operation, action: 'database');

      // PostgreSQL SQLSTATE 23505: unique_violation.
      case '23505':
        if (detailsText.contains('primary_account_currency_conflict')) {
          return const ConflictFailure(
            resource: 'account',
            code: 'primary_account_currency_conflict',
          );
        }
        return ConflictFailure(resource: operation, code: 'unique_violation');

      // PostgreSQL SQLSTATE 22P02: invalid_text_representation (e.g. bad UUID).
      case '22P02':
        return ValidationFailure(field: operation, code: 'invalid_input');

      // PostgreSQL SQLSTATE 23514: check_violation.
      case '23514':
        return ValidationFailure(
          field: operation,
          code: 'constraint_violation',
        );

      // PostgREST JWT / authentication failures (distinct from 403/404).
      case 'PGRST301':
      case 'PGRST302':
      case 'PGRST303':
      case '401':
        return const UnauthenticatedFailure(code: 'session_expired');
    }

    final diagnosticParts = <String>[
      if (code != null && code.isNotEmpty) 'code=$code',
      if (error.message.trim().isNotEmpty) error.message.trim(),
      if (error.details != null && error.details.toString().trim().isNotEmpty)
        error.details.toString().trim(),
      if (error.hint != null && error.hint!.trim().isNotEmpty)
        error.hint!.trim(),
    ];

    return UnexpectedFailure(
      cause: _redactSensitiveText(diagnosticParts.join(' | ')),
      stackTrace: stackTrace,
    );
  }

  static BankingFailure _mapAuthException(
    AuthException error,
    StackTrace stackTrace,
  ) {
    final code = error.code?.trim().toLowerCase();
    final statusCode = error.statusCode?.trim();

    switch (code) {
      case 'invalid_credentials':
      case 'invalid_grant':
        return const UnauthenticatedFailure(code: 'invalid_credentials');
      case 'email_not_confirmed':
        return const UnauthenticatedFailure(code: 'email_not_confirmed');
      case 'session_expired':
      case 'session_not_found':
      case 'refresh_token_not_found':
      case 'refresh_token_already_used':
      case 'bad_jwt':
        return const UnauthenticatedFailure(code: 'session_expired');
      case 'user_already_exists':
      case 'email_exists':
        return const ConflictFailure(resource: 'user', code: 'duplicate_email');
      case 'email_address_invalid':
        return const ValidationFailure(field: 'email', code: 'invalid');
      case 'validation_failed':
        return _mapValidationFailed(error.message);
      case 'weak_password':
        return const ValidationFailure(
          field: 'password',
          code: 'weak_password',
        );
      case 'over_request_rate_limit':
      case 'over_email_send_rate_limit':
        return const ConflictFailure(resource: 'auth', code: 'rate_limited');
    }

    if (statusCode == '429') {
      return const ConflictFailure(resource: 'auth', code: 'rate_limited');
    }

    return UnexpectedFailure(
      cause: _redactSensitiveText(error.message),
      stackTrace: stackTrace,
    );
  }

  static ValidationFailure _mapValidationFailed(String message) {
    final normalized = message.toLowerCase();
    final mentionsEmail = normalized.contains('email');
    final mentionsPassword = normalized.contains('password');

    if (mentionsEmail && !mentionsPassword) {
      return const ValidationFailure(field: 'email', code: 'invalid');
    }
    if (mentionsPassword && !mentionsEmail) {
      return const ValidationFailure(field: 'password', code: 'invalid');
    }
    return const ValidationFailure(field: 'credentials', code: 'invalid');
  }

  static bool _isNetworkTransportException(Object error) {
    if (error is SocketException || error is HttpException) {
      return true;
    }
    final typeName = error.runtimeType.toString();
    return typeName == 'ClientException' ||
        typeName == '_ClientSocketException';
  }

  static String _redactSensitiveText(String input) {
    return input
        .replaceAll(_jwtPattern, '[REDACTED_TOKEN]')
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAll(_supabaseKeyPattern, '[REDACTED_KEY]')
        .replaceAllMapped(
          _sensitiveParamPattern,
          (match) => '${match.group(1)}=[REDACTED]',
        );
  }
}
