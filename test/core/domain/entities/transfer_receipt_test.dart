import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TransferReceipt', () {
    final timestamp = DateTime.utc(2026, 11, 19, 14, 0);

    test(
      'constructs and preserves all fields, nullable recipientAccountId, and Money currency',
      () {
        final receipt = TransferReceipt(
          transferId: 'tr-001',
          senderAccountId: 'NB-100001',
          recipientAccountId: 'NB-200002',
          recipientAccountNumber: 'NB-200002',
          senderTransactionId: 'tx-debit-001',
          recipientTransactionId: 'tx-credit-001',
          amount: Money.fromMinorUnits(75000, currencyCode: 'sar'),
          createdAt: timestamp,
        );

        expect(receipt.transferId, 'tr-001');
        expect(receipt.senderAccountId, 'NB-100001');
        expect(receipt.recipientAccountId, 'NB-200002');
        expect(receipt.recipientAccountNumber, 'NB-200002');
        expect(receipt.senderTransactionId, 'tx-debit-001');
        expect(receipt.recipientTransactionId, 'tx-credit-001');
        expect(receipt.amount.minorUnits, 75000);
        expect(receipt.amount.currencyCode, 'SAR');
        expect(receipt.createdAt, timestamp);

        final remoteReceipt = TransferReceipt(
          transferId: 'tr-002',
          senderAccountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          recipientAccountId: null,
          recipientAccountNumber: 'NB-900003',
          senderTransactionId: 'tx-debit-002',
          recipientTransactionId: 'tx-credit-002',
          amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
          createdAt: timestamp,
        );
        expect(remoteReceipt.recipientAccountId, isNull);
        expect(remoteReceipt.recipientAccountNumber, 'NB-900003');
      },
    );

    test('implements value equality and hashCode', () {
      final a = TransferReceipt(
        transferId: 'tr-001',
        senderAccountId: 'NB-100001',
        recipientAccountId: 'NB-200002',
        recipientAccountNumber: 'NB-200002',
        senderTransactionId: 'tx-debit-001',
        recipientTransactionId: 'tx-credit-001',
        amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
        createdAt: timestamp,
      );
      final b = TransferReceipt(
        transferId: 'tr-001',
        senderAccountId: 'NB-100001',
        recipientAccountId: 'NB-200002',
        recipientAccountNumber: 'NB-200002',
        senderTransactionId: 'tx-debit-001',
        recipientTransactionId: 'tx-credit-001',
        amount: Money.fromMinorUnits(10000, currencyCode: 'usd'),
        createdAt: timestamp,
      );
      final differentAmount = TransferReceipt(
        transferId: 'tr-001',
        senderAccountId: 'NB-100001',
        recipientAccountId: 'NB-200002',
        recipientAccountNumber: 'NB-200002',
        senderTransactionId: 'tx-debit-001',
        recipientTransactionId: 'tx-credit-001',
        amount: Money.fromMinorUnits(10001, currencyCode: 'USD'),
        createdAt: timestamp,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentAmount)));
    });

    test('rejects empty and whitespace-only identifiers', () {
      final amount = Money.fromMinorUnits(500, currencyCode: 'USD');

      for (final invalid in ['', '   ', '\t']) {
        expect(
          () => TransferReceipt(
            transferId: invalid,
            senderAccountId: 'NB-100001',
            recipientAccountId: 'NB-200002',
            recipientAccountNumber: 'NB-200002',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: invalid,
            recipientAccountId: 'NB-200002',
            recipientAccountNumber: 'NB-200002',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: invalid,
            recipientAccountNumber: 'NB-200002',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: null,
            recipientAccountNumber: invalid,
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: 'NB-200002',
            recipientAccountNumber: 'NB-200002',
            senderTransactionId: invalid,
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: 'NB-200002',
            recipientAccountNumber: 'NB-200002',
            senderTransactionId: 'tx-1',
            recipientTransactionId: invalid,
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
      }
    });

    test(
      'rejects self-transfer when sender and recipient account IDs match',
      () {
        final amount = Money.fromMinorUnits(500, currencyCode: 'USD');

        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: 'NB-100001',
            recipientAccountNumber: 'NB-100001',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
        expect(
          () => TransferReceipt(
            transferId: 'tr-1',
            senderAccountId: 'NB-100001',
            recipientAccountId: ' NB-100001 ',
            recipientAccountNumber: 'NB-100001',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: amount,
            createdAt: timestamp,
          ),
          throwsArgumentError,
        );
      },
    );

    test('rejects zero and negative transfer amounts', () {
      expect(
        () => TransferReceipt(
          transferId: 'tr-1',
          senderAccountId: 'NB-100001',
          recipientAccountId: 'NB-200002',
          recipientAccountNumber: 'NB-200002',
          senderTransactionId: 'tx-1',
          recipientTransactionId: 'tx-2',
          amount: Money.zero(currencyCode: 'USD'),
          createdAt: timestamp,
        ),
        throwsArgumentError,
      );
      expect(
        () => TransferReceipt(
          transferId: 'tr-1',
          senderAccountId: 'NB-100001',
          recipientAccountId: 'NB-200002',
          recipientAccountNumber: 'NB-200002',
          senderTransactionId: 'tx-1',
          recipientTransactionId: 'tx-2',
          amount: Money.fromMinorUnits(-1, currencyCode: 'USD'),
          createdAt: timestamp,
        ),
        throwsArgumentError,
      );
    });
  });
}
