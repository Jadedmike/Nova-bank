import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/data/remote/supabase/supabase_error_mapper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final trace = StackTrace.current;

  group('SupabaseErrorMapper.mapAuthError', () {
    test(
      'maps invalid credentials, email_not_confirmed, and session expiry',
      () {
        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Invalid login credentials',
              statusCode: '400',
              code: 'invalid_credentials',
            ),
            trace,
            operation: 'login',
          ),
          const UnauthenticatedFailure(code: 'invalid_credentials'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Email not confirmed',
              statusCode: '400',
              code: 'email_not_confirmed',
            ),
            trace,
            operation: 'login',
          ),
          const UnauthenticatedFailure(code: 'email_not_confirmed'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            AuthSessionMissingException(),
            trace,
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Refresh token not found',
              statusCode: '400',
              code: 'refresh_token_not_found',
            ),
            trace,
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );
      },
    );

    test(
      'maps duplicate email, invalid email, weak password, and rate limits',
      () {
        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'User already registered',
              statusCode: '422',
              code: 'user_already_exists',
            ),
            trace,
            operation: 'register',
          ),
          const ConflictFailure(resource: 'user', code: 'duplicate_email'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Unable to validate email address: invalid format',
              statusCode: '400',
              code: 'email_address_invalid',
            ),
            trace,
          ),
          const ValidationFailure(field: 'email', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            AuthWeakPasswordException(
              message: 'Password should be at least 6 characters',
              statusCode: '422',
              reasons: const ['length'],
            ),
            trace,
          ),
          const ValidationFailure(field: 'password', code: 'weak_password'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Rate limit exceeded',
              statusCode: '429',
              code: 'over_request_rate_limit',
            ),
            trace,
          ),
          const ConflictFailure(resource: 'auth', code: 'rate_limited'),
        );
      },
    );

    test('maps network, retryable fetch, and timeout exceptions', () {
      expect(
        SupabaseErrorMapper.mapAuthError(
          const SocketException('Failed host lookup'),
          trace,
        ),
        isA<NetworkFailure>(),
      );

      expect(
        SupabaseErrorMapper.mapAuthError(
          const HttpException('Connection closed'),
          trace,
        ),
        isA<NetworkFailure>(),
      );

      expect(
        SupabaseErrorMapper.mapAuthError(
          AuthRetryableFetchException(message: 'Network error'),
          trace,
        ),
        isA<NetworkFailure>(),
      );

      expect(
        SupabaseErrorMapper.mapAuthError(
          TimeoutException('Timed out'),
          trace,
          operation: 'login',
        ),
        isA<TimeoutFailure>().having((f) => f.operation, 'operation', 'login'),
      );
    });

    test(
      'maps unknown exceptions safely and redacts sensitive tokens and secrets',
      () {
        final failure = SupabaseErrorMapper.mapAuthError(
          const AuthException(
            'Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.sig '
            'sb_secret_abc123 password=mysecret refresh_token=tok_xyz',
            statusCode: '500',
            code: 'internal_error',
          ),
          trace,
        );

        expect(failure, isA<UnexpectedFailure>());
        final causeText = (failure as UnexpectedFailure).cause.toString();
        expect(causeText, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
        expect(causeText, isNot(contains('sb_secret_abc123')));
        expect(causeText, isNot(contains('mysecret')));
        expect(causeText, isNot(contains('tok_xyz')));
      },
    );

    test(
      'maps AuthUnknownException wrapping SocketException, TimeoutException, and non-network error',
      () {
        expect(
          SupabaseErrorMapper.mapAuthError(
            AuthUnknownException(
              message: 'Transport error',
              originalError: const SocketException('Offline'),
            ),
            trace,
          ),
          isA<NetworkFailure>(),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            AuthUnknownException(
              message: 'Timed out',
              originalError: TimeoutException('Deadline exceeded'),
            ),
            trace,
            operation: 'login',
          ),
          isA<TimeoutFailure>().having(
            (f) => f.operation,
            'operation',
            'login',
          ),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            AuthUnknownException(
              message: 'Unexpected server payload',
              originalError: const FormatException('Bad JSON'),
            ),
            trace,
          ),
          isA<UnexpectedFailure>(),
        );
      },
    );

    test('maps AuthInvalidJwtException to session_expired', () {
      expect(
        SupabaseErrorMapper.mapAuthError(
          AuthInvalidJwtException('JWT invalid'),
          trace,
        ),
        const UnauthenticatedFailure(code: 'session_expired'),
      );
    });

    test(
      'maps validation_failed conservatively without misattributing ambiguous errors to email',
      () {
        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Email address is invalid',
              statusCode: '400',
              code: 'validation_failed',
            ),
            trace,
          ),
          const ValidationFailure(field: 'email', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Password format invalid',
              statusCode: '400',
              code: 'validation_failed',
            ),
            trace,
          ),
          const ValidationFailure(field: 'password', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapAuthError(
            const AuthApiException(
              'Missing required parameter',
              statusCode: '400',
              code: 'validation_failed',
            ),
            trace,
          ),
          const ValidationFailure(field: 'credentials', code: 'invalid'),
        );
      },
    );

    test(
      'redacts URL-encoded and mixed-case sensitive values while keeping readable diagnostics',
      () {
        final failure = SupabaseErrorMapper.mapAuthError(
          const AuthException(
            'Callback failed at /auth?access_token%3Dsec_acc_1&refresh_token%3Dsec_ref_2 '
            'API_KEY%3Asec_api_3 Password=sec_pw_4 SB_SECRET_UPPER_5; normal_info=ok',
            statusCode: '500',
            code: 'internal_error',
          ),
          trace,
        );

        final causeText = (failure as UnexpectedFailure).cause.toString();
        expect(causeText, contains('Callback failed at /auth'));
        expect(causeText, contains('normal_info=ok'));
        expect(causeText, isNot(contains('sec_acc_1')));
        expect(causeText, isNot(contains('sec_ref_2')));
        expect(causeText, isNot(contains('sec_api_3')));
        expect(causeText, isNot(contains('sec_pw_4')));
        expect(causeText, isNot(contains('SB_SECRET_UPPER_5')));
      },
    );
  });

  group('SupabaseErrorMapper.mapDatabaseError', () {
    test('maps SQLSTATE 42501, 23505, 22P02, and 23514 accurately', () {
      expect(
        SupabaseErrorMapper.mapDatabaseError(
          const PostgrestException(
            message: 'permission denied for table bank_accounts',
            code: '42501',
          ),
          trace,
          operation: 'bank_accounts',
        ),
        const UnauthorizedFailure(
          resource: 'bank_accounts',
          action: 'database',
        ),
      );

      expect(
        SupabaseErrorMapper.mapDatabaseError(
          const PostgrestException(
            message: 'duplicate key value violates unique constraint',
            code: '23505',
          ),
          trace,
          operation: 'provision_account',
        ),
        const ConflictFailure(
          resource: 'provision_account',
          code: 'unique_violation',
        ),
      );

      expect(
        SupabaseErrorMapper.mapDatabaseError(
          const PostgrestException(
            message: 'invalid input syntax for type uuid',
            code: '22P02',
          ),
          trace,
          operation: 'accountId',
        ),
        const ValidationFailure(field: 'accountId', code: 'invalid_input'),
      );

      expect(
        SupabaseErrorMapper.mapDatabaseError(
          const PostgrestException(
            message: 'new row violates check constraint',
            code: '23514',
          ),
          trace,
          operation: 'profile',
        ),
        const ValidationFailure(field: 'profile', code: 'constraint_violation'),
      );
    });

    test(
      'maps expired/invalid JWT and auth session errors to session_expired',
      () {
        for (final code in ['PGRST301', 'PGRST302', 'PGRST303', '401']) {
          expect(
            SupabaseErrorMapper.mapDatabaseError(
              PostgrestException(message: 'JWT expired', code: code),
              trace,
            ),
            const UnauthenticatedFailure(code: 'session_expired'),
          );
        }

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            AuthSessionMissingException(),
            trace,
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );
        expect(
          SupabaseErrorMapper.mapDatabaseError(
            AuthInvalidJwtException('bad jwt'),
            trace,
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );
      },
    );

    test('does not misclassify PGRST116 or 404 as UnauthorizedFailure', () {
      final emptySingle = SupabaseErrorMapper.mapDatabaseError(
        const PostgrestException(
          message: 'JSON object requested, multiple (or no) rows returned',
          code: 'PGRST116',
        ),
        trace,
      );
      expect(emptySingle, isNot(isA<UnauthorizedFailure>()));
      expect(emptySingle, isA<UnexpectedFailure>());

      final notFoundHttp = SupabaseErrorMapper.mapDatabaseError(
        const PostgrestException(message: 'Not found', code: '404'),
        trace,
      );
      expect(notFoundHttp, isNot(isA<UnauthorizedFailure>()));
      expect(notFoundHttp, isA<UnexpectedFailure>());
    });

    test('maps network and timeout exceptions', () {
      expect(
        SupabaseErrorMapper.mapDatabaseError(
          const SocketException('No route to host'),
          trace,
        ),
        isA<NetworkFailure>(),
      );

      expect(
        SupabaseErrorMapper.mapDatabaseError(
          TimeoutException('Query timed out'),
          trace,
          operation: 'get_accounts',
        ),
        isA<TimeoutFailure>().having(
          (f) => f.operation,
          'operation',
          'get_accounts',
        ),
      );
    });

    test('maps unknown database errors safely and redacts sensitive data', () {
      final failure = SupabaseErrorMapper.mapDatabaseError(
        const PostgrestException(
          message:
              'Query failed with Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.sig',
          code: 'XX000',
          details: 'apikey=sb_secret_db_leak_1 password=dbpass',
          hint: 'refresh_token=tok_db_leak_2',
        ),
        trace,
      );

      expect(failure, isA<UnexpectedFailure>());
      final causeText = (failure as UnexpectedFailure).cause.toString();
      expect(causeText, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
      expect(causeText, isNot(contains('sb_secret_db_leak_1')));
      expect(causeText, isNot(contains('dbpass')));
      expect(causeText, isNot(contains('tok_db_leak_2')));
    });

    test(
      'maps RPC SQLSTATE 28000, P0002, 22023, primary_account_currency_conflict, and getSession Auth exceptions',
      () {
        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Authentication required',
              code: '28000',
              details: 'unauthenticated',
            ),
            trace,
            operation: 'provision_primary_account',
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'User profile not found',
              code: 'P0002',
              details: 'profile_not_found',
            ),
            trace,
            operation: 'provision_primary_account',
          ),
          const NotFoundFailure(resource: 'profile'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Unsupported currency code',
              code: '22023',
              details: 'unsupported_currency',
            ),
            trace,
            operation: 'provision_primary_account',
          ),
          const ValidationFailure(field: 'currencyCode', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message:
                  'Primary account already exists with a different currency',
              code: '23505',
              details: 'primary_account_currency_conflict',
            ),
            trace,
            operation: 'provision_primary_account',
          ),
          const ConflictFailure(
            resource: 'account',
            code: 'primary_account_currency_conflict',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            AuthRetryableFetchException(message: 'Network down during refresh'),
            trace,
          ),
          isA<NetworkFailure>(),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            AuthUnknownException(
              message: 'Refresh timed out',
              originalError: TimeoutException('Deadline exceeded'),
            ),
            trace,
            operation: 'get_accounts',
          ),
          isA<TimeoutFailure>().having(
            (f) => f.operation,
            'operation',
            'get_accounts',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const AuthApiException(
              'Refresh token not found',
              statusCode: '400',
              code: 'refresh_token_not_found',
            ),
            trace,
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );
      },
    );
  });
}
