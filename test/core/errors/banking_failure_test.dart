import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BankingFailure', () {
    test('constructs all failure variants and preserves structured fields', () {
      final requiredAmount = Money.fromMinorUnits(15000, currencyCode: 'USD');
      final availableAmount = Money.fromMinorUnits(5000, currencyCode: 'USD');
      final rootCause = StateError('disk error');
      final trace = StackTrace.current;

      const validation = ValidationFailure(
        field: 'amount',
        code: 'non_positive',
      );
      const unauthenticated = UnauthenticatedFailure(code: 'session_expired');
      const unauthorized = UnauthorizedFailure(
        resource: 'account',
        action: 'withdraw',
      );
      const notFound = NotFoundFailure(
        resource: 'recipient',
        identifier: 'NB-999999',
      );
      final insufficientFunds = InsufficientFundsFailure(
        requiredAmount: requiredAmount,
        availableAmount: availableAmount,
      );
      const conflict = ConflictFailure(
        resource: 'user',
        code: 'duplicate_username',
      );
      final storage = StorageFailure(
        operation: 'save_transfer',
        cause: rootCause,
      );
      final unexpected = UnexpectedFailure(cause: rootCause, stackTrace: trace);

      expect(validation.field, 'amount');
      expect(validation.code, 'non_positive');

      expect(unauthenticated.code, 'session_expired');
      expect(const UnauthenticatedFailure().code, 'unauthenticated');

      expect(unauthorized.resource, 'account');
      expect(unauthorized.action, 'withdraw');

      expect(notFound.resource, 'recipient');
      expect(notFound.identifier, 'NB-999999');

      expect(insufficientFunds.requiredAmount, requiredAmount);
      expect(insufficientFunds.availableAmount, availableAmount);

      expect(conflict.resource, 'user');
      expect(conflict.code, 'duplicate_username');

      expect(storage.operation, 'save_transfer');
      expect(storage.cause, rootCause);

      expect(unexpected.cause, rootCause);
      expect(unexpected.stackTrace, trace);
    });

    test(
      'distinguishes every sealed failure variant via exhaustive pattern matching',
      () {
        String classify(BankingFailure failure) => switch (failure) {
          ValidationFailure(:final field, :final code) =>
            'validation:$field:$code',
          UnauthenticatedFailure(:final code) => 'unauthenticated:$code',
          UnauthorizedFailure(:final resource, :final action) =>
            'unauthorized:$resource:$action',
          NotFoundFailure(:final resource, :final identifier) =>
            'not_found:$resource:$identifier',
          InsufficientFundsFailure(
            :final requiredAmount,
            :final availableAmount,
          ) =>
            'insufficient:${requiredAmount.minorUnits}:${availableAmount.minorUnits}',
          ConflictFailure(:final resource, :final code) =>
            'conflict:$resource:$code',
          StorageFailure(:final operation) => 'storage:$operation',
          NetworkFailure(:final code) => 'network:$code',
          TimeoutFailure(:final operation) => 'timeout:$operation',
          UnexpectedFailure(:final cause) => 'unexpected:$cause',
        };

        final samples = <BankingFailure>[
          const ValidationFailure(field: 'username', code: 'too_short'),
          const UnauthenticatedFailure(),
          const UnauthorizedFailure(resource: 'account', action: 'read'),
          const NotFoundFailure(resource: 'account', identifier: 'NB-100001'),
          InsufficientFundsFailure(
            requiredAmount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
            availableAmount: Money.fromMinorUnits(400, currencyCode: 'USD'),
          ),
          const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
          const StorageFailure(operation: 'read_account'),
          const NetworkFailure(),
          const TimeoutFailure(operation: 'transfer'),
          const UnexpectedFailure(cause: 'boom'),
        ];

        expect(
          samples.map(classify).toList(),
          equals([
            'validation:username:too_short',
            'unauthenticated:unauthenticated',
            'unauthorized:account:read',
            'not_found:account:NB-100001',
            'insufficient:1000:400',
            'conflict:transfer:self_transfer',
            'storage:read_account',
            'network:network_unavailable',
            'timeout:transfer',
            'unexpected:boom',
          ]),
        );
      },
    );

    test('supports value equality and hashCode for failure instances', () {
      final a = InsufficientFundsFailure(
        requiredAmount: Money.fromMinorUnits(500, currencyCode: 'USD'),
        availableAmount: Money.fromMinorUnits(100, currencyCode: 'USD'),
      );
      final b = InsufficientFundsFailure(
        requiredAmount: Money.fromMinorUnits(500, currencyCode: 'usd'),
        availableAmount: Money.fromMinorUnits(100, currencyCode: 'usd'),
      );
      final c = InsufficientFundsFailure(
        requiredAmount: Money.fromMinorUnits(600, currencyCode: 'USD'),
        availableAmount: Money.fromMinorUnits(100, currencyCode: 'USD'),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(c)));
    });

    test(
      'supports NetworkFailure and TimeoutFailure defaults, equality, and toString',
      () {
        const defaultNetwork = NetworkFailure();
        const customNetwork = NetworkFailure(
          code: 'dns_lookup_failed',
          cause: 'socket error',
        );
        const customNetworkCopy = NetworkFailure(
          code: 'dns_lookup_failed',
          cause: 'socket error',
        );

        expect(defaultNetwork.code, 'network_unavailable');
        expect(defaultNetwork.cause, isNull);
        expect(customNetwork, equals(customNetworkCopy));
        expect(customNetwork.hashCode, equals(customNetworkCopy.hashCode));
        expect(customNetwork, isNot(equals(defaultNetwork)));
        expect(customNetwork.toString(), contains('dns_lookup_failed'));

        const defaultTimeout = TimeoutFailure();
        const transferTimeout = TimeoutFailure(
          operation: 'transfer',
          cause: 'deadline exceeded',
        );
        const transferTimeoutCopy = TimeoutFailure(
          operation: 'transfer',
          cause: 'deadline exceeded',
        );

        expect(defaultTimeout.operation, isNull);
        expect(transferTimeout, equals(transferTimeoutCopy));
        expect(transferTimeout.hashCode, equals(transferTimeoutCopy.hashCode));
        expect(transferTimeout, isNot(equals(defaultTimeout)));
        expect(transferTimeout.toString(), contains('transfer'));
      },
    );
  });
}
