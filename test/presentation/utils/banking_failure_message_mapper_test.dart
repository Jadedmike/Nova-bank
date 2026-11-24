import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/presentation/utils/banking_failure_message_mapper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final usd100 = Money.fromMinorUnits(10000, currencyCode: 'USD');
  final usd50 = Money.fromMinorUnits(5000, currencyCode: 'USD');

  final insufficientFunds = InsufficientFundsFailure(
    requiredAmount: usd100,
    availableAmount: usd50,
  );
  const storageFailure = StorageFailure(operation: 'test_op');
  const unauthenticatedFailure = UnauthenticatedFailure(
    code: 'invalid_credentials',
  );
  const unauthorizedFailure = UnauthorizedFailure(
    resource: 'account',
    action: 'read',
  );
  const unexpectedFailure = UnexpectedFailure(cause: 'unexpected');

  group('BankingFailureMessageMapper.storageErrorMessage', () {
    test('all four mappers return the exact shared StorageFailure message', () {
      expect(
        BankingFailureMessageMapper.storageErrorMessage,
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forRegister(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(storageFailure),
        'Storage error. Please try again.',
      );
    });
  });

  group('BankingFailureMessageMapper.forDashboard', () {
    test('maps every concrete BankingFailure subtype and special case', () {
      expect(
        BankingFailureMessageMapper.forDashboard(insufficientFunds),
        'Insufficient balance',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const NotFoundFailure(
            resource: 'recipient_account',
            identifier: 'NB-999999',
          ),
        ),
        'Recipient account not found',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const NotFoundFailure(resource: 'account', identifier: 'NB-200001'),
        ),
        'Account not found',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
        ),
        'Cannot transfer to the same account',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const ConflictFailure(resource: 'user', code: 'duplicate_username'),
        ),
        'Operation failed. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const ValidationFailure(field: 'amount', code: 'non_positive'),
        ),
        'Enter valid amount',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(
          const ValidationFailure(field: 'recipientAccountId', code: 'empty'),
        ),
        'Enter valid data',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(unauthenticatedFailure),
        'Session expired. Please log in again.',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(unauthorizedFailure),
        'Unauthorized operation',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forDashboard(unexpectedFailure),
        'Operation failed. Please try again.',
      );
    });
  });

  group('BankingFailureMessageMapper.forLogin', () {
    test(
      'maps UnauthenticatedFailure and all ValidationFailure cases to generic invalid-credentials message',
      () {
        expect(
          BankingFailureMessageMapper.forLogin(unauthenticatedFailure),
          'Invalid email or password',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const ValidationFailure(field: 'username', code: 'empty'),
          ),
          'Invalid email or password',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const ValidationFailure(field: 'password', code: 'too_short'),
          ),
          'Invalid email or password',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const ValidationFailure(field: 'other', code: 'invalid'),
          ),
          'Invalid email or password',
        );
      },
    );

    test('maps StorageFailure and all remaining concrete failure subtypes', () {
      expect(
        BankingFailureMessageMapper.forLogin(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(unauthorizedFailure),
        'Login failed. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(
          const NotFoundFailure(resource: 'user'),
        ),
        'Login failed. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(insufficientFunds),
        'Login failed. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(
          const ConflictFailure(resource: 'user', code: 'duplicate_username'),
        ),
        'Login failed. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forLogin(unexpectedFailure),
        'Login failed. Please try again.',
      );
    });
  });

  group('BankingFailureMessageMapper.forRegister', () {
    test(
      'maps duplicate username, specific field/code ValidationFailures, and non-special ValidationFailure',
      () {
        expect(
          BankingFailureMessageMapper.forRegister(
            const ConflictFailure(resource: 'user', code: 'duplicate_username'),
          ),
          'Username already exists',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'username', code: 'empty'),
          ),
          'Username cannot be empty',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'username', code: 'too_short'),
          ),
          'Username must be at least 3 characters',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'password', code: 'empty'),
          ),
          'Password cannot be empty',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'password', code: 'too_short'),
          ),
          'Password must be at least 6 characters',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'username', code: 'invalid'),
          ),
          'Invalid registration details',
        );
      },
    );

    test(
      'maps StorageFailure, non-special ConflictFailure, and all remaining concrete failure subtypes',
      () {
        expect(
          BankingFailureMessageMapper.forRegister(storageFailure),
          'Storage error. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ConflictFailure(resource: 'user', code: 'other_conflict'),
          ),
          'Registration failed. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(unauthenticatedFailure),
          'Registration failed. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(unauthorizedFailure),
          'Registration failed. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const NotFoundFailure(resource: 'account'),
          ),
          'Registration failed. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(insufficientFunds),
          'Registration failed. Please try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(unexpectedFailure),
          'Registration failed. Please try again.',
        );
      },
    );
  });

  group('BankingFailureMessageMapper.forSplash', () {
    test('maps StorageFailure and all seven remaining concrete subtypes', () {
      expect(
        BankingFailureMessageMapper.forSplash(storageFailure),
        'Storage error. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(
          const ValidationFailure(field: 'username', code: 'empty'),
        ),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(unauthenticatedFailure),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(unauthorizedFailure),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(
          const NotFoundFailure(resource: 'user'),
        ),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(insufficientFunds),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(
          const ConflictFailure(resource: 'user', code: 'duplicate_username'),
        ),
        'Unable to verify account status. Please try again.',
      );
      expect(
        BankingFailureMessageMapper.forSplash(unexpectedFailure),
        'Unable to verify account status. Please try again.',
      );
    });
  });

  group('BankingFailureMessageMapper PHASE-02.1 variants', () {
    const networkFailure = NetworkFailure();
    const timeoutFailure = TimeoutFailure(operation: 'transfer');

    test('maps NetworkFailure and TimeoutFailure across all four mappers', () {
      expect(
        BankingFailureMessageMapper.forDashboard(networkFailure),
        BankingFailureMessageMapper.networkErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forLogin(networkFailure),
        BankingFailureMessageMapper.networkErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forRegister(networkFailure),
        BankingFailureMessageMapper.networkErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forSplash(networkFailure),
        BankingFailureMessageMapper.networkErrorMessage,
      );

      expect(
        BankingFailureMessageMapper.forDashboard(timeoutFailure),
        BankingFailureMessageMapper.timeoutErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forLogin(timeoutFailure),
        BankingFailureMessageMapper.timeoutErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forRegister(timeoutFailure),
        BankingFailureMessageMapper.timeoutErrorMessage,
      );
      expect(
        BankingFailureMessageMapper.forSplash(timeoutFailure),
        BankingFailureMessageMapper.timeoutErrorMessage,
      );
    });

    test(
      'maps email validation, duplicate_email, and idempotency_key_reused',
      () {
        expect(
          BankingFailureMessageMapper.forLogin(
            const UnauthenticatedFailure(code: 'invalid_credentials'),
          ),
          'Invalid email or password',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const ValidationFailure(field: 'email', code: 'invalid_format'),
          ),
          'Invalid email or password',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ConflictFailure(resource: 'user', code: 'duplicate_email'),
          ),
          'Email already exists',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'email', code: 'empty'),
          ),
          'Email cannot be empty',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'email', code: 'invalid_format'),
          ),
          'Enter a valid email address',
        );
        expect(
          BankingFailureMessageMapper.forDashboard(
            const ConflictFailure(
              resource: 'idempotency_key',
              code: 'idempotency_key_reused',
            ),
          ),
          'Duplicate request conflict. Please start a new operation.',
        );
      },
    );

    test(
      'maps email_not_confirmed, session_expired, rate_limited, and weak_password',
      () {
        expect(
          BankingFailureMessageMapper.forLogin(
            const UnauthenticatedFailure(code: 'email_not_confirmed'),
          ),
          'Please confirm your email before logging in.',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const UnauthenticatedFailure(code: 'session_expired'),
          ),
          'Session expired. Please log in again.',
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const ConflictFailure(resource: 'auth', code: 'rate_limited'),
          ),
          'Too many attempts. Please wait a moment and try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ConflictFailure(resource: 'auth', code: 'rate_limited'),
          ),
          'Too many attempts. Please wait a moment and try again.',
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ValidationFailure(field: 'password', code: 'weak_password'),
          ),
          'Password does not meet security requirements',
        );
      },
    );
  });
}
