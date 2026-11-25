import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  BankTransaction makeTx(String id, DateTime createdAt) {
    return BankTransaction(
      id: id,
      accountId: 'acc-1',
      type: BankTransactionType.deposit,
      amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
      createdAt: createdAt,
      description: 'Deposit $id',
    );
  }

  group('TransactionCursor', () {
    test(
      'normalizes createdAt to UTC, trims id, and implements value equality',
      () {
        final utc = DateTime.utc(2026, 11, 25, 12, 30);
        final local = utc.toLocal();

        final a = TransactionCursor(createdAt: utc, id: 'tx-100');
        final b = TransactionCursor(createdAt: local, id: '  tx-100  ');
        final c = TransactionCursor(createdAt: utc, id: 'tx-101');

        expect(a.createdAt.isUtc, isTrue);
        expect(b.id, 'tx-100');
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(c)));
      },
    );

    test('rejects empty or whitespace-only id', () {
      final now = DateTime.utc(2026, 11, 25, 12, 0);
      for (final invalid in ['', '   ', '\n\t']) {
        expect(
          () => TransactionCursor(createdAt: now, id: invalid),
          throwsArgumentError,
        );
      }
    });
  });

  group('TransactionPage', () {
    test(
      'wraps items defensively as an unmodifiable list and supports empty pages',
      () {
        final emptyPage = TransactionPage(
          items: const <BankTransaction>[],
          hasMore: false,
        );
        expect(emptyPage.items, isEmpty);
        expect(emptyPage.hasMore, isFalse);
        expect(emptyPage.nextCursor, isNull);
        expect(
          () => emptyPage.items.add(makeTx('tx-1', DateTime.utc(2026, 11, 25))),
          throwsUnsupportedError,
        );

        final source = <BankTransaction>[
          makeTx('tx-2', DateTime.utc(2026, 11, 25, 10, 2)),
        ];
        final page = TransactionPage(
          items: source,
          nextCursor: TransactionCursor(
            createdAt: DateTime.utc(2026, 11, 25, 10, 2),
            id: 'tx-2',
          ),
          hasMore: true,
        );
        source.clear();

        expect(page.items, hasLength(1));
        expect(page.items.first.id, 'tx-2');
        expect(page.hasMore, isTrue);
        expect(page.nextCursor?.id, 'tx-2');
      },
    );

    test('enforces consistency between hasMore, items, and nextCursor', () {
      final tx = makeTx('tx-1', DateTime.utc(2026, 11, 25, 10, 0));
      final cursor = TransactionCursor(createdAt: tx.createdAt, id: tx.id);

      expect(
        () => TransactionPage(items: [tx], hasMore: true, nextCursor: null),
        throwsArgumentError,
      );
      expect(
        () => TransactionPage(
          items: const <BankTransaction>[],
          hasMore: true,
          nextCursor: cursor,
        ),
        throwsArgumentError,
      );
      expect(
        () => TransactionPage(items: [tx], hasMore: false, nextCursor: cursor),
        throwsArgumentError,
      );
    });

    test('implements deep value equality and hashCode', () {
      final t1 = DateTime.utc(2026, 11, 25, 10, 1);
      final t2 = DateTime.utc(2026, 11, 25, 10, 2);

      final pageA = TransactionPage(
        items: [makeTx('tx-2', t2), makeTx('tx-1', t1)],
        nextCursor: TransactionCursor(createdAt: t1, id: 'tx-1'),
        hasMore: true,
      );
      final pageB = TransactionPage(
        items: [makeTx('tx-2', t2), makeTx('tx-1', t1)],
        nextCursor: TransactionCursor(createdAt: t1, id: 'tx-1'),
        hasMore: true,
      );
      final pageDifferent = TransactionPage(
        items: [makeTx('tx-2', t2)],
        hasMore: false,
      );

      expect(pageA, equals(pageB));
      expect(pageA.hashCode, equals(pageB.hashCode));
      expect(pageA, isNot(equals(pageDifferent)));
    });
  });
}
