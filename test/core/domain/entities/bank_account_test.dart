import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BankAccount', () {
    test('constructs and preserves id, ownerUserId, and Money currency/balance', () {
      final balance = Money.fromMinorUnits(500000, currencyCode: 'eur');
      final account = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        balance: balance,
      );

      expect(account.id, 'NB-100001');
      expect(account.ownerUserId, 'usr-001');
      expect(account.balance, balance);
      expect(account.balance.minorUnits, 500000);
      expect(account.balance.currencyCode, 'EUR');
    });

    test('allows zero-valued Money balance', () {
      final account = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        balance: Money.zero(currencyCode: 'USD'),
      );

      expect(account.balance.isZero, isTrue);
      expect(account.balance.currencyCode, 'USD');
    });

    test('implements value equality and hashCode across fields and currency', () {
      final a = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        balance: Money.fromMinorUnits(12500, currencyCode: 'USD'),
      );
      final b = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        balance: Money.fromMinorUnits(12500, currencyCode: 'usd'),
      );
      final differentCurrency = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-001',
        balance: Money.fromMinorUnits(12500, currencyCode: 'EUR'),
      );
      final differentOwner = BankAccount(
        id: 'NB-100001',
        ownerUserId: 'usr-002',
        balance: Money.fromMinorUnits(12500, currencyCode: 'USD'),
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentCurrency)));
      expect(a, isNot(equals(differentOwner)));
    });

    test('rejects empty and whitespace-only id or ownerUserId', () {
      final balance = Money.fromMinorUnits(1000, currencyCode: 'USD');

      for (final invalid in ['', '   ', '\t']) {
        expect(
          () => BankAccount(
            id: invalid,
            ownerUserId: 'usr-001',
            balance: balance,
          ),
          throwsArgumentError,
        );
        expect(
          () => BankAccount(
            id: 'NB-100001',
            ownerUserId: invalid,
            balance: balance,
          ),
          throwsArgumentError,
        );
      }
    });
  });
}
