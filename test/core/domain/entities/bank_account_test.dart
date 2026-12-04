import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BankAccount', () {
    test(
      'constructs and preserves distinct id, accountNumber, ownerUserId, status, and Money balance',
      () {
        final balance = Money.fromMinorUnits(500000, currencyCode: 'eur');
        final account = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: 'usr-001',
          accountNumber: 'NB-100001',
          balance: balance,
        );

        expect(account.id, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
        expect(account.accountNumber, 'NB-100001');
        expect(account.id, isNot(equals(account.accountNumber)));
        expect(account.ownerUserId, 'usr-001');
        expect(account.balance, balance);
        expect(account.balance.minorUnits, 500000);
        expect(account.balance.currencyCode, 'EUR');
        expect(account.status, BankAccountStatus.active);
      },
    );

    test('supports all BankAccountStatus values and copyWith', () {
      final base = BankAccount(
        id: 'acc-uuid-1',
        ownerUserId: 'usr-001',
        accountNumber: 'NB-100001',
        balance: Money.zero(currencyCode: 'USD'),
      );

      final frozen = base.copyWith(status: BankAccountStatus.frozen);
      final closed = base.copyWith(
        balance: Money.fromMinorUnits(2500, currencyCode: 'USD'),
        status: BankAccountStatus.closed,
      );

      expect(base.status, BankAccountStatus.active);
      expect(frozen.status, BankAccountStatus.frozen);
      expect(frozen.accountNumber, 'NB-100001');
      expect(closed.status, BankAccountStatus.closed);
      expect(closed.balance.minorUnits, 2500);
      expect(closed.id, base.id);
    });

    test('allows zero-valued Money balance', () {
      final account = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        accountNumber: 'NB-100001',
        balance: Money.zero(currencyCode: 'USD'),
      );

      expect(account.balance.isZero, isTrue);
      expect(account.balance.currencyCode, 'USD');
    });

    test(
      'implements value equality and hashCode across fields, accountNumber, status, and currency',
      () {
        final a = BankAccount(
          id: 'acc-1',
          ownerUserId: 'usr-001',
          accountNumber: 'NB-100001',
          balance: Money.fromMinorUnits(12500, currencyCode: 'USD'),
        );
        final b = BankAccount(
          id: 'acc-1',
          ownerUserId: 'usr-001',
          accountNumber: 'NB-100001',
          balance: Money.fromMinorUnits(12500, currencyCode: 'usd'),
        );
        final differentNumber = a.copyWith(accountNumber: 'NB-100002');
        final differentStatus = a.copyWith(status: BankAccountStatus.frozen);
        final differentCurrency = a.copyWith(
          balance: Money.fromMinorUnits(12500, currencyCode: 'EUR'),
        );
        final differentOwner = a.copyWith(ownerUserId: 'usr-002');

        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(differentNumber)));
        expect(a, isNot(equals(differentStatus)));
        expect(a, isNot(equals(differentCurrency)));
        expect(a, isNot(equals(differentOwner)));
      },
    );

    test(
      'rejects empty and whitespace-only id, ownerUserId, or accountNumber',
      () {
        final balance = Money.fromMinorUnits(1000, currencyCode: 'USD');

        for (final invalid in ['', '   ', '\t']) {
          expect(
            () => BankAccount(
              id: invalid,
              ownerUserId: 'usr-001',
              accountNumber: 'NB-100001',
              balance: balance,
            ),
            throwsArgumentError,
          );
          expect(
            () => BankAccount(
              id: 'acc-1',
              ownerUserId: invalid,
              accountNumber: 'NB-100001',
              balance: balance,
            ),
            throwsArgumentError,
          );
          expect(
            () => BankAccount(
              id: 'acc-1',
              ownerUserId: 'usr-001',
              accountNumber: invalid,
              balance: balance,
            ),
            throwsArgumentError,
          );
        }
      },
    );
  });
}
