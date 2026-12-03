import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/money.dart';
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

    test(
      'maps SQLSTATE 22003 balance_overflow and generic numeric overflow',
      () {
        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Account balance exceeds maximum supported limit',
              code: '22003',
              details: 'balance_overflow',
            ),
            trace,
            operation: 'admin_deposit',
          ),
          const ValidationFailure(field: 'amount', code: 'overflow'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'bigint out of range',
              code: '22003',
              details: 'numeric_overflow',
            ),
            trace,
            operation: 'withdraw_funds',
          ),
          const ValidationFailure(
            field: 'withdraw_funds',
            code: 'out_of_range',
          ),
        );
      },
    );

    test(
      'maps all SQLSTATE 22023 financial operation parameter validation details',
      () {
        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Amount must be positive',
              code: '22023',
              details: 'invalid_amount',
            ),
            trace,
            operation: 'withdraw_funds',
          ),
          const ValidationFailure(field: 'amount', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Idempotency key must be a valid UUID',
              code: '22023',
              details: 'invalid_idempotency_key',
            ),
            trace,
            operation: 'transfer_funds',
          ),
          const ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Account number is invalid',
              code: '22023',
              details: 'invalid_account_number',
            ),
            trace,
            operation: 'admin_deposit',
          ),
          const ValidationFailure(field: 'accountNumber', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Recipient account is not active',
              code: '22023',
              details: 'recipient_account_not_active',
            ),
            trace,
            operation: 'transfer_funds',
          ),
          const ConflictFailure(
            resource: 'recipient_account',
            code: 'account_not_active',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Source account is not active',
              code: '22023',
              details: 'account_not_active',
            ),
            trace,
            operation: 'withdraw_funds',
          ),
          const ConflictFailure(
            resource: 'account',
            code: 'account_not_active',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Currency mismatch between accounts',
              code: '22023',
              details: 'currency_mismatch',
            ),
            trace,
            operation: 'transfer_funds',
          ),
          const ValidationFailure(field: 'currencyCode', code: 'mismatch'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Fractional precision mismatch',
              code: '22023',
              details: 'fractional_precision_mismatch',
            ),
            trace,
            operation: 'transfer_funds',
          ),
          const ValidationFailure(field: 'fractionalDigits', code: 'mismatch'),
        );
      },
    );

    test(
      'maps SQLSTATE P0001 insufficient_funds with valid, missing, empty, negative, overflow, and malformed HINT values',
      () {
        final requested = Money.fromMinorUnits(25000, currencyCode: 'USD');

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Insufficient funds',
              code: 'P0001',
              details: 'insufficient_funds',
              hint: '12500',
            ),
            trace,
            operation: 'withdraw_funds',
            requestedAmount: requested,
          ),
          InsufficientFundsFailure(
            requiredAmount: requested,
            availableAmount: Money.fromMinorUnits(12500, currencyCode: 'USD'),
          ),
        );

        // Missing (null), empty, malformed, negative, and out-of-range HINTs
        // must all safely fall back to zero available balance without throwing.
        for (final badHint in <String?>[
          null,
          '',
          '   ',
          'not-a-number',
          '-500',
          '9999999999999999999999',
        ]) {
          expect(
            SupabaseErrorMapper.mapDatabaseError(
              PostgrestException(
                message: 'Insufficient funds',
                code: 'P0001',
                details: 'insufficient_funds',
                hint: badHint,
              ),
              trace,
              operation: 'withdraw_funds',
              requestedAmount: requested,
            ),
            InsufficientFundsFailure(
              requiredAmount: requested,
              availableAmount: Money.zero(currencyCode: 'USD'),
            ),
          );
        }

        // Non-insufficient_funds P0001 must not be misclassified.
        final otherRaise = SupabaseErrorMapper.mapDatabaseError(
          const PostgrestException(
            message: 'Custom raised exception',
            code: 'P0001',
            details: 'unexpected_domain_rule',
          ),
          trace,
          operation: 'withdraw_funds',
        );
        expect(otherRaise, isA<UnexpectedFailure>());
      },
    );

    test(
      'maps Virtual Cards RPC PostgrestException SQLSTATE and DETAIL codes accurately',
      () {
        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Virtual card not found',
              code: 'P0002',
              details: 'virtual_card_not_found',
            ),
            trace,
            operation: 'set_virtual_card_status',
          ),
          const NotFoundFailure(resource: 'virtual_card'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Account not found',
              code: 'P0002',
              details: 'account_not_found',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const NotFoundFailure(resource: 'account'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Closed virtual card cannot change status',
              code: '22023',
              details: 'virtual_card_closed',
            ),
            trace,
            operation: 'set_virtual_card_status',
          ),
          const ConflictFailure(
            resource: 'virtual_card',
            code: 'virtual_card_closed',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Maximum custom virtual card limit reached',
              code: '22023',
              details: 'custom_card_limit_reached',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const ConflictFailure(
            resource: 'virtual_card',
            code: 'custom_card_limit_reached',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Card ID is required',
              code: '22023',
              details: 'invalid_card_id',
            ),
            trace,
            operation: 'set_virtual_card_status',
          ),
          const ValidationFailure(field: 'cardId', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Account ID is required',
              code: '22023',
              details: 'invalid_account_id',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const ValidationFailure(field: 'accountId', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Invalid cardholder name',
              code: '22023',
              details: 'invalid_cardholder_name',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const ValidationFailure(field: 'cardholderName', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Invalid virtual card status',
              code: '22023',
              details: 'invalid_card_status',
            ),
            trace,
            operation: 'set_virtual_card_status',
          ),
          const ValidationFailure(field: 'cardStatus', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Idempotency key is required',
              code: '22023',
              details: 'invalid_idempotency_key',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message:
                  'Idempotency key reused with a different request payload',
              code: '23505',
              details: 'idempotency_key_reused',
            ),
            trace,
            operation: 'create_virtual_card',
          ),
          const ConflictFailure(
            resource: 'create_virtual_card',
            code: 'idempotency_key_reused',
          ),
        );

        expect(
          SupabaseErrorMapper.mapDatabaseError(
            const PostgrestException(
              message: 'Authentication required',
              code: '28000',
              details: 'unauthenticated',
            ),
            trace,
            operation: 'set_virtual_card_status',
          ),
          const UnauthenticatedFailure(code: 'session_expired'),
        );
      },
    );
  });
}
