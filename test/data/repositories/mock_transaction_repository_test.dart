import 'dart:typed_data';

import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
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

  Result<List<BankTransaction>> getTransactionsResult =
      const Success<List<BankTransaction>>(<BankTransaction>[]);

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async {
    calls.add('getTransactions');
    lastAccountId = accountId;
    return getTransactionsResult;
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
  });
}
