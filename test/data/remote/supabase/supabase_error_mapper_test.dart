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
}
