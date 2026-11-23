import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BankTransaction', () {
    final timestamp = DateTime.utc(2026, 11, 19, 12, 30);

    test('constructs all transaction types and preserves Money currency', () {
      for (final type in BankTransactionType.values) {
        final tx = BankTransaction(
          id: 'tx-${type.name}',
          accountId: 'NB-100001',
          type: type,
          amount: Money.fromMinorUnits(25050, currencyCode: 'gbp'),
          createdAt: timestamp,
          description: 'Note for ${type.name}',
        );

        expect(tx.id, 'tx-${type.name}');
        expect(tx.accountId, 'NB-100001');
        expect(tx.type, type);
        expect(tx.amount.minorUnits, 25050);
        expect(tx.amount.currencyCode, 'GBP');
        expect(tx.createdAt, timestamp);
        expect(tx.description, 'Note for ${type.name}');
      }
    });

    test('supports optional null description and value equality', () {
      final a = BankTransaction(
        id: 'tx-1',
        accountId: 'NB-100001',
        type: BankTransactionType.deposit,
        amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        createdAt: timestamp,
      );
      final b = BankTransaction(
        id: 'tx-1',
        accountId: 'NB-100001',
        type: BankTransactionType.deposit,
        amount: Money.fromMinorUnits(5000, currencyCode: 'usd'),
        createdAt: timestamp,
      );
      final withDescription = BankTransaction(
        id: 'tx-1',
        accountId: 'NB-100001',
        type: BankTransactionType.deposit,
        amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        createdAt: timestamp,
        description: 'Salary',
      );

      expect(a.description, isNull);
      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(withDescription)));
    });

    test('rejects empty and whitespace-only id or accountId', () {
      final amount = Money.fromMinorUnits(100, currencyCode: 'USD');

      for (final invalid in ['', '   ', '\n']) {
        expect(
          () => BankTransaction(
            id: invalid,
            accountId: 'NB-100001',
            type: BankTransactionType.deposit,
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => BankTransaction(
            id: 'tx-1',
            accountId: invalid,
            type: BankTransactionType.withdrawal,
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
      }
    });

    test('rejects zero and negative transaction amounts', () {
      final zeroAmount = Money.zero(currencyCode: 'USD');
      final negativeAmount = Money.fromMinorUnits(-100, currencyCode: 'USD');

      expect(
        () => BankTransaction(
          id: 'tx-1',
          accountId: 'NB-100001',
          type: BankTransactionType.deposit,
          amount: zeroAmount,
          createdAt: timestamp,
        ),
        throwsArgumentError,
      );
      expect(
        () => BankTransaction(
          id: 'tx-2',
          accountId: 'NB-100001',
          type: BankTransactionType.transferDebit,
          amount: negativeAmount,
          createdAt: timestamp,
        ),
        throwsArgumentError,
      );
    });
  });
}
