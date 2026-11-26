import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AdminDepositReceipt', () {
    final timestamp = DateTime.utc(2026, 11, 26, 12, 0);

    test('constructs and preserves all fields and Money metadata', () {
      final receipt = AdminDepositReceipt(
        transactionId: 'tx-dep-001',
        accountNumber: ' NB-900002 ',
        amount: Money.fromMinorUnits(12500, currencyCode: 'usd'),
        balance: Money.fromMinorUnits(62500, currencyCode: 'USD'),
        performedByUserId: '10000000-0000-4000-8000-000000000001',
        createdAt: timestamp,
      );

      expect(receipt.transactionId, 'tx-dep-001');
      expect(receipt.accountNumber, 'NB-900002');
      expect(receipt.amount.minorUnits, 12500);
      expect(receipt.balance.minorUnits, 62500);
      expect(receipt.currencyCode, 'USD');
      expect(receipt.performedByUserId, '10000000-0000-4000-8000-000000000001');
      expect(receipt.createdAt, timestamp);
    });

    test('implements value equality and hashCode', () {
      final a = AdminDepositReceipt(
        transactionId: 'tx-dep-001',
        accountNumber: 'NB-900002',
        amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        balance: Money.fromMinorUnits(15000, currencyCode: 'USD'),
        performedByUserId: 'admin-1',
        createdAt: timestamp,
      );
      final b = AdminDepositReceipt(
        transactionId: 'tx-dep-001',
        accountNumber: 'NB-900002',
        amount: Money.fromMinorUnits(5000, currencyCode: 'usd'),
        balance: Money.fromMinorUnits(15000, currencyCode: 'USD'),
        performedByUserId: 'admin-1',
        createdAt: timestamp,
      );
      final different = AdminDepositReceipt(
        transactionId: 'tx-dep-002',
        accountNumber: 'NB-900002',
        amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        balance: Money.fromMinorUnits(15000, currencyCode: 'USD'),
        performedByUserId: 'admin-1',
        createdAt: timestamp,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(different)));
    });

    test(
      'rejects empty identifiers, non-positive amount, negative balance, and currency mismatch',
      () {
        final validAmount = Money.fromMinorUnits(500, currencyCode: 'USD');
        final validBalance = Money.fromMinorUnits(500, currencyCode: 'USD');

        expect(
          () => AdminDepositReceipt(
            transactionId: '   ',
            accountNumber: 'NB-900002',
            amount: validAmount,
            balance: validBalance,
            performedByUserId: 'admin-1',
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => AdminDepositReceipt(
            transactionId: 'tx-1',
            accountNumber: '',
            amount: validAmount,
            balance: validBalance,
            performedByUserId: 'admin-1',
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => AdminDepositReceipt(
            transactionId: 'tx-1',
            accountNumber: 'NB-900002',
            amount: Money.zero(currencyCode: 'USD'),
            balance: validBalance,
            performedByUserId: 'admin-1',
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => AdminDepositReceipt(
            transactionId: 'tx-1',
            accountNumber: 'NB-900002',
            amount: validAmount,
            balance: Money.fromMinorUnits(-1, currencyCode: 'USD'),
            performedByUserId: 'admin-1',
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => AdminDepositReceipt(
            transactionId: 'tx-1',
            accountNumber: 'NB-900002',
            amount: validAmount,
            balance: Money.fromMinorUnits(500, currencyCode: 'EUR'),
            performedByUserId: 'admin-1',
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
      },
    );
  });
}
