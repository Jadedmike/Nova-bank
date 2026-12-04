import 'dart:typed_data';

import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _SpyMockBankingApi implements MockBankingApi {
  final List<String> calls = <String>[];
  String? lastAccountId;
  int? lastLimit;
  TransactionCursor? lastCursor;

  Result<List<BankTransaction>> getTransactionsResult =
      const Success<List<BankTransaction>>(<BankTransaction>[]);
  Result<TransactionPage> getTransactionsPageResult = Success<TransactionPage>(
    TransactionPage(items: const <BankTransaction>[], hasMore: false),
  );

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async {
    calls.add('getTransactions');
    lastAccountId = accountId;
    return getTransactionsResult;
  }

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    calls.add('getTransactionsPage');
    lastAccountId = accountId;
    lastLimit = limit;
    lastCursor = cursor;
    return getTransactionsPageResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  group('MockTransactionRepository delegation', () {
    late _SpyMockBankingApi spyApi;
    late TransactionRepository repository;

    setUp(() {
      spyApi = _SpyMockBankingApi();
      repository = MockTransactionRepository(api: spyApi);
    });

    test(
      'invokes API once and forwards exact accountId (including blank and whitespace) while returning Success/Failure unchanged',
      () async {
        final expectedSuccess =
            Success<List<BankTransaction>>(<BankTransaction>[
              BankTransaction(
                id: 'tx-1',
                accountId: 'NB-200001',
                type: BankTransactionType.deposit,
                amount: usd(25000),
                createdAt: DateTime.utc(2026, 11, 19, 12, 0),
                description: 'Deposit',
              ),
            ]);
        spyApi.getTransactionsResult = expectedSuccess;

        final successResult = await repository.getTransactions(
          accountId: '  NB-200001  ',
        );

        expect(spyApi.calls, equals(['getTransactions']));
        expect(spyApi.lastAccountId, '  NB-200001  ');
        expect(identical(successResult, expectedSuccess), isTrue);

        const expectedFailure = Failure<List<BankTransaction>>(
          ValidationFailure(field: 'accountId', code: 'empty'),
        );
        spyApi.getTransactionsResult = expectedFailure;

        final blankResult = await repository.getTransactions(accountId: '');
        expect(spyApi.calls, equals(['getTransactions', 'getTransactions']));
        expect(spyApi.lastAccountId, '');
        expect(identical(blankResult, expectedFailure), isTrue);

        final whitespaceResult = await repository.getTransactions(
          accountId: '   ',
        );
        expect(
          spyApi.calls,
          equals(['getTransactions', 'getTransactions', 'getTransactions']),
        );
        expect(spyApi.lastAccountId, '   ');
        expect(identical(whitespaceResult, expectedFailure), isTrue);
      },
    );

    test(
      'getTransactionsPage delegates accountId, limit, and cursor directly to MockBankingApi',
      () async {
        final cursor = TransactionCursor(
          createdAt: DateTime.utc(2026, 11, 19, 12, 0),
          id: 'tx-5',
        );
        final expectedPage = Success<TransactionPage>(
          TransactionPage(items: const <BankTransaction>[], hasMore: false),
        );
        spyApi.getTransactionsPageResult = expectedPage;

        final res = await repository.getTransactionsPage(
          accountId: 'NB-200001',
          limit: 15,
          cursor: cursor,
        );

        expect(spyApi.calls, equals(['getTransactionsPage']));
        expect(spyApi.lastAccountId, 'NB-200001');
        expect(spyApi.lastLimit, 15);
        expect(spyApi.lastCursor, equals(cursor));
        expect(identical(res, expectedPage), isTrue);
      },
    );
  });

  group('MockTransactionRepository integration with real MockBankingApi', () {
    const boxName = 'mock_transaction_repository_test_box';
    late Box<Map> box;
    late MockBankStore store;
    late DateTime currentUtcTime;
    late MockBankingApi api;
    late TransactionRepository repository;

    setUp(() async {
      await Hive.close();
      box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
      final config = MockBankConfig(
        currencyCode: 'USD',
        initialUserBalance: usd(500000),
        demoRecipientAccountId: 'NB-100001',
        demoRecipientInitialBalance: usd(100000),
      );
      store = MockBankStore(box: box, config: config);
      currentUtcTime = DateTime.utc(2026, 11, 19, 16, 0);
      var accountSeq = 200001;
      var entitySeq = 0;
      api = MockBankingApi(
        store: store,
        clock: () => currentUtcTime,
        accountIdGenerator: () => 'NB-${accountSeq++}',
        idGenerator: (prefix) => '$prefix-${++entitySeq}',
      );
      await api.initialize();
      repository = MockTransactionRepository(api: api);
    });

    tearDown(() async {
      if (Hive.isBoxOpen(boxName)) {
        await box.clear();
        await box.close();
      }
      await Hive.close();
    });

    test(
      'enforces session and ownership guards, returns newest-first deposit and withdrawal history, and does not mutate state',
      () async {
        // 1. Unauthenticated history request returns session_required failure.
        expect(
          (await repository.getTransactions(
            accountId: 'NB-100001',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'session_required'),
        );

        // 2. Register a user and retrieve the user's account ID.
        await api.register(username: 'Alice', password: 'secret123');
        final aliceAccount = (await api.getCurrentAccount()).valueOrNull!;
        expect(aliceAccount.id, 'NB-200001');

        // 3. Initially retrieve an empty transaction history.
        final initialHistory = await repository.getTransactions(
          accountId: aliceAccount.id,
        );
        expect(initialHistory, isA<Success<List<BankTransaction>>>());
        expect(initialHistory.valueOrNull, isEmpty);

        // 4. Deposit and withdraw, then verify the history contains expected transactions newest-first.
        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 1);
        await api.deposit(amount: usd(30000));

        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 2);
        await api.withdraw(amount: usd(12000));

        final stateSnapshotBeforeReads = await store.readState();

        final historyAfterOps = (await repository.getTransactions(
          accountId: aliceAccount.id,
        )).valueOrNull!;
        expect(historyAfterOps, hasLength(2));

        expect(historyAfterOps[0].accountId, aliceAccount.id);
        expect(historyAfterOps[0].type, BankTransactionType.withdrawal);
        expect(historyAfterOps[0].amount, usd(12000));
        expect(historyAfterOps[0].createdAt, DateTime.utc(2026, 11, 19, 16, 2));

        expect(historyAfterOps[1].accountId, aliceAccount.id);
        expect(historyAfterOps[1].type, BankTransactionType.deposit);
        expect(historyAfterOps[1].amount, usd(30000));
        expect(historyAfterOps[1].createdAt, DateTime.utc(2026, 11, 19, 16, 1));

        // 5. Requesting the seeded demo account while logged in as Alice returns UnauthorizedFailure.
        final unauthorizedDemoRead = await repository.getTransactions(
          accountId: 'NB-100001',
        );
        expect(
          unauthorizedDemoRead.failureOrNull,
          const UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );

        // 6. Unknown account ID returns NotFoundFailure.
        final unknownAccountRead = await repository.getTransactions(
          accountId: 'NB-999999',
        );
        expect(
          unknownAccountRead.failureOrNull,
          const NotFoundFailure(resource: 'account', identifier: 'NB-999999'),
        );

        // 7. Repository queries must not mutate account balances or transaction history.
        final stateSnapshotAfterReads = await store.readState();
        expect(stateSnapshotAfterReads, equals(stateSnapshotBeforeReads));
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(518000),
        );
      },
    );

    test(
      'getTransactionsPage enforces limit bounds, handles empty pages, tie-breaks by id desc, and paginates without duplicates',
      () async {
        await api.register(username: 'Alice', password: 'secret123');
        final aliceAccount = (await api.getCurrentAccount()).valueOrNull!;

        // Empty page.
        final emptyPage = (await repository.getTransactionsPage(
          accountId: aliceAccount.id,
        )).valueOrNull!;
        expect(emptyPage.items, isEmpty);
        expect(emptyPage.hasMore, isFalse);
        expect(emptyPage.nextCursor, isNull);

        // Limit bounds rejected.
        expect(
          (await repository.getTransactionsPage(
            accountId: aliceAccount.id,
            limit: 0,
          )).failureOrNull,
          const ValidationFailure(field: 'limit', code: 'out_of_range'),
        );
        expect(
          (await repository.getTransactionsPage(
            accountId: aliceAccount.id,
            limit: 101,
          )).failureOrNull,
          const ValidationFailure(field: 'limit', code: 'out_of_range'),
        );

        // Create 5 transactions: two share identical timestamp to test deterministic id DESC tie-breaking.
        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 1);
        await api.deposit(amount: usd(1000)); // tx-2
        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 2);
        await api.deposit(amount: usd(2000)); // tx-3
        await api.deposit(amount: usd(3000)); // tx-4 (same timestamp as tx-3)
        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 3);
        await api.deposit(amount: usd(4000)); // tx-5
        currentUtcTime = DateTime.utc(2026, 11, 19, 16, 4);
        await api.deposit(amount: usd(5000)); // tx-6

        // Page 1 (limit 2): tx-6, tx-5.
        final page1 = (await repository.getTransactionsPage(
          accountId: aliceAccount.id,
          limit: 2,
        )).valueOrNull!;
        expect(page1.items.map((t) => t.id).toList(), equals(['tx-6', 'tx-5']));
        expect(page1.hasMore, isTrue);
        expect(page1.nextCursor, isNotNull);

        // Page 2 (limit 2): tx-4, tx-3 (same timestamp, ordered by id DESC).
        final page2 = (await repository.getTransactionsPage(
          accountId: aliceAccount.id,
          limit: 2,
          cursor: page1.nextCursor,
        )).valueOrNull!;
        expect(page2.items.map((t) => t.id).toList(), equals(['tx-4', 'tx-3']));
        expect(page2.hasMore, isTrue);
        expect(page2.nextCursor, isNotNull);

        // Page 3 (limit 2): tx-2, hasMore=false.
        final page3 = (await repository.getTransactionsPage(
          accountId: aliceAccount.id,
          limit: 2,
          cursor: page2.nextCursor,
        )).valueOrNull!;
        expect(page3.items.map((t) => t.id).toList(), equals(['tx-2']));
        expect(page3.hasMore, isFalse);
        expect(page3.nextCursor, isNull);

        // Verify zero duplicates across all pages.
        final allIds = <String>[
          ...page1.items.map((t) => t.id),
          ...page2.items.map((t) => t.id),
          ...page3.items.map((t) => t.id),
        ];
        expect(allIds.toSet().length, equals(allIds.length));
        expect(allIds, hasLength(5));
      },
    );

    test(
      'L-03 & boundaries: getTransactions matches concatenated getTransactionsPage when insertion order differs from id DESC, supports limits 1 and 100, and denies cross-user access',
      () async {
        await api.register(username: 'Alice', password: 'secret123');
        final aliceAccount = (await api.getCurrentAccount()).valueOrNull!;

        // Cross-user isolation on getTransactionsPage.
        final crossUserPage = await repository.getTransactionsPage(
          accountId: 'NB-100001',
        );
        expect(
          crossUserPage.failureOrNull,
          const UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );

        // Insert 3 same-timestamp transactions whose insertion order differs from lexicographical id DESC.
        final sameTimeIso = DateTime.utc(2026, 11, 20, 9, 0).toIso8601String();
        await store.update<void>((state) {
          final list =
              (state['transactionsByAccount']
                      as Map<String, dynamic>)[aliceAccount.id]
                  as List<dynamic>;
          for (final id in <String>['tx-b', 'tx-c', 'tx-a']) {
            list.add(<String, dynamic>{
              'id': id,
              'accountId': aliceAccount.id,
              'type': BankTransactionType.deposit.name,
              'amountMinorUnits': 1000,
              'currencyCode': 'USD',
              'fractionalDigits': 2,
              'createdAtIso': sameTimeIso,
              'description': 'Deposit $id',
            });
          }
          return (nextState: state, result: null);
        });

        final fullList = (await repository.getTransactions(
          accountId: aliceAccount.id,
        )).valueOrNull!;
        expect(
          fullList.map((t) => t.id).toList(),
          equals(['tx-c', 'tx-b', 'tx-a']),
        );

        // Paginate with inclusive minimum limit=1 and verify exact match with getTransactions().
        final collected = <BankTransaction>[];
        TransactionCursor? cursor;
        while (true) {
          final page = (await repository.getTransactionsPage(
            accountId: aliceAccount.id,
            limit: 1,
            cursor: cursor,
          )).valueOrNull!;
          collected.addAll(page.items);
          if (!page.hasMore) break;
          cursor = page.nextCursor;
        }
        expect(collected, equals(fullList));

        // Inclusive maximum limit=100 succeeds and returns all items in one page.
        final maxLimitPage = (await repository.getTransactionsPage(
          accountId: aliceAccount.id,
          limit: 100,
        )).valueOrNull!;
        expect(maxLimitPage.items, equals(fullList));
        expect(maxLimitPage.hasMore, isFalse);
      },
    );
  });
}
