import 'dart:io';

import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/core/utils/hash_helper.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late Box<Map> box;
  late MockBankConfig config;
  late MockBankStore store;
  late DateTime currentUtcTime;
  late int nextAccountNum;
  late int nextEntitySeq;
  late MockBankingApi api;

  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('nova_bank_api_test_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<Map>('mock_bank_state');
    config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: usd(500000),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: usd(100000),
    );
    store = MockBankStore(box: box, config: config);
    currentUtcTime = DateTime.utc(2026, 11, 19, 10, 0, 0);
    nextAccountNum = 200001;
    nextEntitySeq = 0;

    api = MockBankingApi(
      store: store,
      clock: () => currentUtcTime,
      accountIdGenerator: () => 'NB-${nextAccountNum++}',
      idGenerator: (prefix) => '$prefix-${++nextEntitySeq}',
    );

    await api.initialize();
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  Future<({User user, BankAccount account})> registerUser({
    required String username,
    required String password,
  }) async {
    final userResult = await api.register(
      username: username,
      password: password,
    );
    expect(userResult, isA<Success<User>>());
    final accountResult = await api.getCurrentAccount();
    expect(accountResult, isA<Success<BankAccount?>>());
    return (user: userResult.valueOrNull!, account: accountResult.valueOrNull!);
  }

  group('MockBankingApi authentication and sessions', () {
    test('demo recipient does not count as a registered user', () async {
      final hasUsers = await api.hasRegisteredUsers();
      final currentUser = await api.getCurrentUser();

      expect(hasUsers, const Success<bool>(false));
      expect(currentUser, const Success<User?>(null));
    });

    test(
      'registers multiple users with separate accounts and rejects duplicate usernames case-insensitively',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'password1',
        );
        expect(alice.user.username, 'Alice');
        expect(alice.account.id, 'NB-200001');
        expect(alice.account.balance, usd(500000));
        expect(await api.hasRegisteredUsers(), const Success<bool>(true));

        final duplicateExact = await api.register(
          username: 'Alice',
          password: 'password2',
        );
        expect(
          duplicateExact.failureOrNull,
          const ConflictFailure(resource: 'user', code: 'duplicate_username'),
        );

        final duplicateCaseTrimmed = await api.register(
          username: '  aLiCe  ',
          password: 'password2',
        );
        expect(
          duplicateCaseTrimmed.failureOrNull,
          const ConflictFailure(resource: 'user', code: 'duplicate_username'),
        );

        final bob = await registerUser(username: 'Bob', password: 'password2');
        expect(bob.user.id, isNot(alice.user.id));
        expect(bob.account.id, 'NB-200002');
        expect(bob.account.ownerUserId, bob.user.id);
        expect(await api.getCurrentUser(), Success<User?>(bob.user));
      },
    );

    test(
      'login validates credentials, manages active session, and logout preserves registered accounts',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        await registerUser(username: 'Bob', password: 'secret456');

        final logoutResult = await api.logout();
        expect(logoutResult, Result.voidSuccess);
        expect(await api.getCurrentUser(), const Success<User?>(null));
        expect(await api.hasRegisteredUsers(), const Success<bool>(true));

        final invalidShort = await api.login(
          username: 'al',
          password: 'secret123',
        );
        expect(
          invalidShort.failureOrNull,
          const ValidationFailure(field: 'username', code: 'too_short'),
        );

        final wrongPassword = await api.login(
          username: 'Alice',
          password: 'wrongpassword',
        );
        expect(
          wrongPassword.failureOrNull,
          const UnauthenticatedFailure(code: 'invalid_credentials'),
        );
        expect(await api.getCurrentUser(), const Success<User?>(null));

        final unknownUser = await api.login(
          username: 'Charlie',
          password: 'secret123',
        );
        expect(
          unknownUser.failureOrNull,
          const UnauthenticatedFailure(code: 'invalid_credentials'),
        );

        final loginAlice = await api.login(
          username: ' alice ',
          password: 'secret123',
        );
        expect(loginAlice, Success<User>(alice.user));
        expect(await api.getCurrentUser(), Success<User?>(alice.user));
        final aliceAccount = await api.getCurrentAccount();
        expect(aliceAccount.valueOrNull, alice.account);
      },
    );

    test(
      'rejects account and transaction operations without an active session even with invalid parameters',
      () async {
        final accountRes = await api.getCurrentAccount();
        final depositRes = await api.deposit(amount: usd(0));
        final withdrawRes = await api.withdraw(amount: usd(-500));
        final transferRes = await api.transfer(
          recipientAccountId: '',
          amount: usd(-1),
        );
        final txRes = await api.getTransactions(accountId: '   ');

        expect(accountRes.failureOrNull, isA<UnauthenticatedFailure>());
        expect(depositRes.failureOrNull, isA<UnauthenticatedFailure>());
        expect(withdrawRes.failureOrNull, isA<UnauthenticatedFailure>());
        expect(transferRes.failureOrNull, isA<UnauthenticatedFailure>());
        expect(txRes.failureOrNull, isA<UnauthenticatedFailure>());
      },
    );

    test(
      'rejects stale session IDs and demo recipient owner ID as active session across all protected APIs',
      () async {
        await registerUser(username: 'Alice', password: 'secret123');

        for (final invalidSessionId in <String>[
          'usr-missing',
          MockBankConfig.demoRecipientOwnerId,
        ]) {
          await store.update<void>((state) {
            state['activeSessionUserId'] = invalidSessionId;
            return (nextState: state, result: null);
          });

          expect(
            await api.getCurrentUser(),
            const Success<User?>(null),
            reason: 'getCurrentUser should return null for "$invalidSessionId"',
          );
          expect(
            (await api.getCurrentAccount()).failureOrNull,
            isA<UnauthenticatedFailure>(),
          );
          expect(
            (await api.deposit(amount: usd(1000))).failureOrNull,
            isA<UnauthenticatedFailure>(),
          );
          expect(
            (await api.withdraw(amount: usd(1000))).failureOrNull,
            isA<UnauthenticatedFailure>(),
          );
          expect(
            (await api.transfer(
              recipientAccountId: 'NB-100001',
              amount: usd(1000),
            )).failureOrNull,
            isA<UnauthenticatedFailure>(),
          );
          expect(
            (await api.getTransactions(accountId: 'NB-100001')).failureOrNull,
            isA<UnauthenticatedFailure>(),
          );
        }
      },
    );
  });

  group('MockBankingApi deposits and withdrawals', () {
    test(
      'deposit adds funds, records deposit transaction, and rejects invalid amounts',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );

        final zeroResult = await api.deposit(amount: usd(0));
        expect(
          zeroResult.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'non_positive'),
        );

        final negativeResult = await api.deposit(amount: usd(-500));
        expect(
          negativeResult.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'non_positive'),
        );

        final depositResult = await api.deposit(amount: usd(25050));
        expect(depositResult, isA<Success<BankAccount>>());
        expect(depositResult.valueOrNull!.balance, usd(525050));

        final txs = await api.getTransactions(accountId: alice.account.id);
        expect(txs.valueOrNull, hasLength(1));
        expect(txs.valueOrNull!.single.type, BankTransactionType.deposit);
        expect(txs.valueOrNull!.single.amount, usd(25050));
      },
    );

    test(
      'withdraw deducts funds up to full balance and rejects insufficient funds or invalid amounts',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );

        final invalidZero = await api.withdraw(amount: usd(0));
        expect(
          invalidZero.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'non_positive'),
        );

        final invalidNegative = await api.withdraw(amount: usd(-100));
        expect(
          invalidNegative.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'non_positive'),
        );

        final insufficient = await api.withdraw(amount: usd(500001));
        expect(
          insufficient.failureOrNull,
          InsufficientFundsFailure(
            requiredAmount: usd(500001),
            availableAmount: usd(500000),
          ),
        );
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
          isEmpty,
        );

        final partial = await api.withdraw(amount: usd(120000));
        expect(partial.valueOrNull!.balance, usd(380000));

        final exactRemaining = await api.withdraw(amount: usd(380000));
        expect(exactRemaining.valueOrNull!.balance, usd(0));

        final txs = await api.getTransactions(accountId: alice.account.id);
        expect(txs.valueOrNull, hasLength(2));
        expect(
          txs.valueOrNull!.every(
            (t) => t.type == BankTransactionType.withdrawal,
          ),
          isTrue,
        );
      },
    );

    test(
      'rejects currency mismatches on deposit, withdrawal, and transfer',
      () async {
        await registerUser(username: 'Alice', password: 'secret123');
        final eur = Money.fromMinorUnits(1000, currencyCode: 'EUR');

        final depositMismatch = await api.deposit(amount: eur);
        final withdrawMismatch = await api.withdraw(amount: eur);
        final transferMismatch = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: eur,
        );

        const expected = ValidationFailure(
          field: 'currencyCode',
          code: 'currency_mismatch',
        );
        expect(depositMismatch.failureOrNull, expected);
        expect(withdrawMismatch.failureOrNull, expected);
        expect(transferMismatch.failureOrNull, expected);
      },
    );
  });

  group('MockBankingApi transfers and transaction history', () {
    test(
      'successful transfer debits sender, credits recipient, conserves total balance, and links receipt transactions',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final bob = await registerUser(username: 'Bob', password: 'secret456');

        await api.login(username: 'Alice', password: 'secret123');
        final senderBefore =
            (await api.getCurrentAccount()).valueOrNull!.balance;

        await api.login(username: 'Bob', password: 'secret456');
        final recipientBefore =
            (await api.getCurrentAccount()).valueOrNull!.balance;

        await api.login(username: 'Alice', password: 'secret123');
        final transferAmount = usd(125075);
        final receiptResult = await api.transfer(
          recipientAccountId: bob.account.id,
          amount: transferAmount,
        );

        expect(receiptResult, isA<Success<TransferReceipt>>());
        final receipt = receiptResult.valueOrNull!;
        expect(receipt.senderAccountId, alice.account.id);
        expect(receipt.recipientAccountId, bob.account.id);
        expect(receipt.amount, transferAmount);
        expect(
          receipt.senderTransactionId,
          isNot(equals(receipt.recipientTransactionId)),
        );

        final senderAfter =
            (await api.getCurrentAccount()).valueOrNull!.balance;
        expect(senderAfter, usd(374925));

        final aliceTxs = (await api.getTransactions(
          accountId: alice.account.id,
        )).valueOrNull!;
        expect(aliceTxs, hasLength(1));
        expect(aliceTxs.single.id, receipt.senderTransactionId);
        expect(aliceTxs.single.type, BankTransactionType.transferDebit);
        expect(aliceTxs.single.amount, transferAmount);

        await api.login(username: 'Bob', password: 'secret456');
        final recipientAfter =
            (await api.getCurrentAccount()).valueOrNull!.balance;
        expect(recipientAfter, usd(625075));

        final bobTxs = (await api.getTransactions(
          accountId: bob.account.id,
        )).valueOrNull!;
        expect(bobTxs, hasLength(1));
        expect(bobTxs.single.id, receipt.recipientTransactionId);
        expect(bobTxs.single.type, BankTransactionType.transferCredit);
        expect(bobTxs.single.amount, transferAmount);

        // Total system balance across sender and recipient must be conserved.
        expect(
          senderBefore.add(recipientBefore),
          equals(senderAfter.add(recipientAfter)),
        );
      },
    );

    test(
      'supports transferring to the seeded demo recipient account and persists receipt',
      () async {
        await registerUser(username: 'Alice', password: 'secret123');

        final result = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(50000),
        );

        expect(result, isA<Success<TransferReceipt>>());
        final receipt = result.valueOrNull!;
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(450000),
        );

        final rawState = await store.readState();
        final demoMap =
            (rawState['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoMap['balanceMinorUnits'], 150000);

        final demoTxs =
            (rawState['transactionsByAccount']
                    as Map<String, dynamic>)['NB-100001']
                as List<dynamic>;
        expect(demoTxs, hasLength(1));
        expect((demoTxs.single as Map)['id'], receipt.recipientTransactionId);
        expect(
          (rawState['transferReceipts'] as Map<String, dynamic>).containsKey(
            receipt.transferId,
          ),
          isTrue,
        );
      },
    );

    test(
      'rejects self-transfer, missing recipient, and insufficient funds without partial updates',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );

        final selfTransfer = await api.transfer(
          recipientAccountId: alice.account.id,
          amount: usd(10000),
        );
        expect(
          selfTransfer.failureOrNull,
          const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
        );

        final missingRecipient = await api.transfer(
          recipientAccountId: 'NB-999999',
          amount: usd(10000),
        );
        expect(
          missingRecipient.failureOrNull,
          const NotFoundFailure(
            resource: 'recipient_account',
            identifier: 'NB-999999',
          ),
        );

        final insufficientTransfer = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(900000),
        );
        expect(
          insufficientTransfer.failureOrNull,
          InsufficientFundsFailure(
            requiredAmount: usd(900000),
            availableAmount: usd(500000),
          ),
        );

        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
          isEmpty,
        );
      },
    );

    test(
      'returns transaction history ordered newest first including equal-timestamp tie-breaking and blocks other accounts',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final bob = await registerUser(username: 'Bob', password: 'secret456');

        await api.login(username: 'Alice', password: 'secret123');
        currentUtcTime = DateTime.utc(2026, 11, 19, 10, 0, 0);
        await api.deposit(amount: usd(10000));

        currentUtcTime = DateTime.utc(2026, 11, 19, 10, 1, 0);
        await api.withdraw(amount: usd(5000));

        // Keep the exact same timestamp for two consecutive events on Alice's ledger.
        currentUtcTime = DateTime.utc(2026, 11, 19, 10, 2, 0);
        await api.transfer(
          recipientAccountId: bob.account.id,
          amount: usd(2000),
        );

        await api.login(username: 'Bob', password: 'secret456');
        await api.transfer(
          recipientAccountId: alice.account.id,
          amount: usd(1500),
        );

        await api.login(username: 'Alice', password: 'secret123');
        final aliceHistory = (await api.getTransactions(
          accountId: alice.account.id,
        )).valueOrNull!;
        expect(aliceHistory, hasLength(4));
        expect(
          aliceHistory.map((tx) => tx.type).toList(),
          equals([
            BankTransactionType.transferDebit,
            BankTransactionType.transferCredit,
            BankTransactionType.withdrawal,
            BankTransactionType.deposit,
          ]),
        );

        final bobUnauthorized = await api.getTransactions(
          accountId: bob.account.id,
        );
        expect(
          bobUnauthorized.failureOrNull,
          const UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );

        final demoUnauthorized = await api.getTransactions(
          accountId: 'NB-100001',
        );
        expect(
          demoUnauthorized.failureOrNull,
          const UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );
      },
    );
  });

  group('MockBankingApi ID generation and persistence integrity', () {
    test(
      'prevents transaction ID collisions across different account ledgers and skips empty/whitespace IDs',
      () async {
        final candidateQueue = <String>[
          'usr-alice',
          '',
          '   ',
          'tx-shared',
          'usr-bob',
          'tx-shared', // Collides with Alice's ledger!
          '   ',
          'tx-bob-unique',
        ];
        var idx = 0;

        final deterministicApi = MockBankingApi(
          store: store,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${nextAccountNum++}',
          idGenerator: (_) => candidateQueue[idx++],
        );

        await deterministicApi.register(
          username: 'Alice',
          password: 'secret123',
        );
        await deterministicApi.deposit(amount: usd(1000));

        final bob = await deterministicApi.register(
          username: 'Bob',
          password: 'secret456',
        );
        expect(bob.valueOrNull!.id, 'usr-bob');

        await deterministicApi.deposit(amount: usd(2000));
        final bobAccount =
            (await deterministicApi.getCurrentAccount()).valueOrNull!;
        final bobTxs = (await deterministicApi.getTransactions(
          accountId: bobAccount.id,
        )).valueOrNull!;
        expect(bobTxs.single.id, 'tx-bob-unique');
      },
    );

    test(
      'fails cleanly without mutating state when ID generator always emits empty or whitespace IDs',
      () async {
        await registerUser(username: 'Alice', password: 'secret123');

        final brokenIdApi = MockBankingApi(
          store: store,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${nextAccountNum++}',
          idGenerator: (_) => '   ',
        );

        final result = await brokenIdApi.deposit(amount: usd(5000));
        expect(result.failureOrNull, isA<UnexpectedFailure>());
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
      },
    );

    test(
      'persists hashed passwords, balances, transactions, and receipts across reopening Hive box',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final bob = await registerUser(username: 'Bob', password: 'secret456');

        await api.login(username: 'Alice', password: 'secret123');
        await api.deposit(amount: usd(10000));
        final receiptRes = await api.transfer(
          recipientAccountId: bob.account.id,
          amount: usd(25000),
        );
        final receipt = receiptRes.valueOrNull!;

        await box.close();

        final reopenedBox = await Hive.openBox<Map>('mock_bank_state');
        final reopenedStore = MockBankStore(box: reopenedBox, config: config);
        final reopenedApi = MockBankingApi(
          store: reopenedStore,
          clock: () => currentUtcTime,
        );
        await reopenedApi.initialize();

        // Raw state keeps password hashes (never plaintext) and transfer receipts.
        final rawState = await reopenedStore.readState();
        final storedAlice =
            (rawState['users'] as Map<String, dynamic>)[alice.user.id]
                as Map<String, dynamic>;
        expect(
          storedAlice['passwordHash'],
          HashHelper.hashPassword('secret123'),
        );
        expect(storedAlice.values, isNot(contains('secret123')));
        expect(
          (rawState['transferReceipts']
              as Map<String, dynamic>)[receipt.transferId],
          isNotNull,
        );

        final restoredUser = (await reopenedApi.getCurrentUser()).valueOrNull;
        expect(restoredUser, alice.user);

        final restoredAccount =
            (await reopenedApi.getCurrentAccount()).valueOrNull!;
        expect(restoredAccount.balance, usd(485000));

        final restoredTxs = (await reopenedApi.getTransactions(
          accountId: alice.account.id,
        )).valueOrNull!;
        expect(restoredTxs, hasLength(2));
      },
    );
  });

  group('MockBankingApi concurrency and storage failures', () {
    test('concurrent withdrawals cannot overspend account balance', () async {
      final alice = await registerUser(
        username: 'Alice',
        password: 'secret123',
      );

      // Five concurrent 2000.00 USD withdrawals on a 5000.00 USD balance:
      // only 2 can succeed; 3 must fail with InsufficientFundsFailure.
      final results = await Future.wait(
        List.generate(5, (_) => api.withdraw(amount: usd(200000))),
      );

      final successes = results.whereType<Success<BankAccount>>().length;
      final insufficientCount = results
          .where((r) => r.failureOrNull is InsufficientFundsFailure)
          .length;

      expect(successes, 2);
      expect(insufficientCount, 3);
      expect((await api.getCurrentAccount()).valueOrNull!.balance, usd(100000));
      expect(
        (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
        hasLength(2),
      );
    });

    test(
      'concurrent transfers conserve total funds and produce consistent ledgers',
      () async {
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final bob = await registerUser(username: 'Bob', password: 'secret456');

        await api.login(username: 'Alice', password: 'secret123');

        // Six concurrent 1500.00 USD transfers from Alice (5000.00 USD) to Bob (5000.00 USD):
        // exactly 3 can succeed (4500.00 USD transferred); 3 must fail.
        final results = await Future.wait(
          List.generate(
            6,
            (_) => api.transfer(
              recipientAccountId: bob.account.id,
              amount: usd(150000),
            ),
          ),
        );

        final successes = results.whereType<Success<TransferReceipt>>().length;
        final insufficientCount = results
            .where((r) => r.failureOrNull is InsufficientFundsFailure)
            .length;

        expect(successes, 3);
        expect(insufficientCount, 3);

        final aliceBalance =
            (await api.getCurrentAccount()).valueOrNull!.balance;
        expect(aliceBalance, usd(50000));
        final aliceTxs = (await api.getTransactions(
          accountId: alice.account.id,
        )).valueOrNull!;
        expect(aliceTxs, hasLength(3));
        expect(
          aliceTxs.every((tx) => tx.type == BankTransactionType.transferDebit),
          isTrue,
        );

        await api.login(username: 'Bob', password: 'secret456');
        final bobBalance = (await api.getCurrentAccount()).valueOrNull!.balance;
        expect(bobBalance, usd(950000));
        final bobTxs = (await api.getTransactions(
          accountId: bob.account.id,
        )).valueOrNull!;
        expect(bobTxs, hasLength(3));
        expect(
          bobTxs.every((tx) => tx.type == BankTransactionType.transferCredit),
          isTrue,
        );

        expect(aliceBalance.add(bobBalance), usd(1000000));
      },
    );

    test(
      'maps closed Hive box and malformed persisted state to StorageFailure',
      () async {
        await box.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': 99,
          'activeSessionUserId': null,
          'users': <String, dynamic>{},
          'accounts': <String, dynamic>{},
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });
        expect(
          (await api.hasRegisteredUsers()).failureOrNull,
          isA<StorageFailure>(),
        );
        expect(
          (await api.getCurrentAccount()).failureOrNull,
          isA<StorageFailure>(),
        );

        await box.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': MockBankStore.currentSchemaVersion,
          'activeSessionUserId': null,
          'users': <String, dynamic>{},
          // Missing 'accounts' map
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });
        expect(
          (await api.login(
            username: 'Alice',
            password: 'secret123',
          )).failureOrNull,
          isA<StorageFailure>(),
        );

        await box.close();

        final result = await api.hasRegisteredUsers();
        expect(result.failureOrNull, isA<StorageFailure>());
      },
    );

    test(
      'maps malformed persisted inner record fields and write-path I/O errors to StorageFailure',
      () async {
        final failingBox = _ApiFailingWriteBox(box);
        final guardedStore = MockBankStore(box: failingBox, config: config);
        final guardedApi = MockBankingApi(
          store: guardedStore,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${nextAccountNum++}',
          idGenerator: (prefix) => '$prefix-${++nextEntitySeq}',
        );

        await guardedApi.initialize();
        final registerResult = await guardedApi.register(
          username: 'Alice',
          password: 'secret123',
        );
        expect(registerResult, isA<Success<User>>());

        // Write failure during deposit maps to StorageFailure without altering persisted balance.
        failingBox.writeError = const FileSystemException(
          'Simulated I/O failure',
        );
        final failedDeposit = await guardedApi.deposit(amount: usd(2500));
        expect(
          failedDeposit.failureOrNull,
          isA<StorageFailure>()
              .having((f) => f.operation, 'operation', 'deposit')
              .having(
                (f) => f.cause,
                'cause',
                isA<MockBankStorageException>().having(
                  (e) => e.code,
                  'code',
                  'write_failed',
                ),
              ),
        );
        failingBox.writeError = null;
        expect(
          (await guardedApi.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );

        final alice = registerResult.valueOrNull!;
        final accountId =
            (await guardedApi.getCurrentAccount()).valueOrNull!.id;

        // Corrupt account balanceMinorUnits in Hive -> StorageFailure (not UnexpectedFailure).
        final corruptedAccountState = await guardedStore.readState();
        ((corruptedAccountState['accounts'] as Map<String, dynamic>)[accountId]
                as Map<String, dynamic>)['balanceMinorUnits'] =
            'bad-balance';
        await box.put(MockBankStore.stateKey, corruptedAccountState);

        expect(
          (await guardedApi.getCurrentAccount()).failureOrNull,
          isA<StorageFailure>(),
        );
        expect(
          (await guardedApi.deposit(amount: usd(1000))).failureOrNull,
          isA<StorageFailure>(),
        );

        // Corrupt transaction record type/timestamp -> StorageFailure (not UnexpectedFailure).
        final corruptedTxState = <String, dynamic>{
          'schemaVersion': MockBankStore.currentSchemaVersion,
          'activeSessionUserId': alice.id,
          'users': <String, dynamic>{
            alice.id: <String, dynamic>{
              'id': alice.id,
              'username': 'Alice',
              'normalizedUsername': 'alice',
              'passwordHash': HashHelper.hashPassword('secret123'),
            },
          },
          'accounts': <String, dynamic>{
            'NB-100001': <String, dynamic>{
              'id': 'NB-100001',
              'ownerUserId': MockBankConfig.demoRecipientOwnerId,
              'balanceMinorUnits': 100000,
              'currencyCode': 'USD',
            },
            accountId: <String, dynamic>{
              'id': accountId,
              'ownerUserId': alice.id,
              'balanceMinorUnits': 500000,
              'currencyCode': 'USD',
            },
          },
          'transactionsByAccount': <String, dynamic>{
            'NB-100001': <dynamic>[],
            accountId: <dynamic>[
              <String, dynamic>{
                'id': 'tx-corrupt',
                'accountId': accountId,
                'type': 'invalidType',
                'amountMinorUnits': 1000,
                'currencyCode': 'USD',
                'createdAtIso': '2026-11-19T10:00:00.000Z',
                'description': null,
              },
            ],
          },
          'transferReceipts': <String, dynamic>{},
        };
        await box.put(MockBankStore.stateKey, corruptedTxState);

        expect(
          (await guardedApi.getTransactions(
            accountId: accountId,
          )).failureOrNull,
          isA<StorageFailure>(),
        );
        expect(
          (await guardedApi.deposit(amount: usd(1000))).failureOrNull,
          isA<StorageFailure>(),
        );
      },
    );

    test(
      'rejects deposit overflow, transfer recipient overflow, and transfer persistence write failure without mutating state',
      () async {
        // Test A — Deposit Overflow
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final maxSafeDepositOverflow = usd(
          Money.maxSafeMinorUnits - 500000 + 1,
        );

        final depositOverflowResult = await api.deposit(
          amount: maxSafeDepositOverflow,
        );
        expect(
          depositOverflowResult.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'overflow'),
        );
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
          isEmpty,
        );

        // Test B — Transfer Recipient Overflow
        await store.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = Money.maxSafeMinorUnits - 100;
          return (nextState: state, result: null);
        });

        final transferOverflowResult = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(101),
        );
        expect(
          transferOverflowResult.failureOrNull,
          const ValidationFailure(field: 'amount', code: 'overflow'),
        );
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
          isEmpty,
        );
        final stateAfterOverflow = await store.readState();
        final demoAfterOverflow =
            (stateAfterOverflow['accounts']
                    as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(
          demoAfterOverflow['balanceMinorUnits'],
          Money.maxSafeMinorUnits - 100,
        );
        expect(
          (stateAfterOverflow['transactionsByAccount']
              as Map<String, dynamic>)['NB-100001'],
          isEmpty,
        );
        expect(
          stateAfterOverflow['transferReceipts'] as Map<String, dynamic>,
          isEmpty,
        );

        // Reset demo recipient balance to 100000 for Test C.
        await store.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 100000;
          return (nextState: state, result: null);
        });

        // Test C — Transfer Persistence Write Failure
        final failingBox = _ApiFailingWriteBox(box);
        final guardedStore = MockBankStore(box: failingBox, config: config);
        final guardedApi = MockBankingApi(
          store: guardedStore,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${nextAccountNum++}',
          idGenerator: (prefix) => '$prefix-${++nextEntitySeq}',
        );

        failingBox.writeError = const FileSystemException(
          'Simulated transfer write failure',
        );

        final failedTransfer = await guardedApi.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(50000),
        );
        expect(
          failedTransfer.failureOrNull,
          isA<StorageFailure>()
              .having((f) => f.operation, 'operation', 'transfer')
              .having(
                (f) => f.cause,
                'cause',
                isA<MockBankStorageException>().having(
                  (e) => e.code,
                  'code',
                  'write_failed',
                ),
              ),
        );

        failingBox.writeError = null;

        expect(
          (await guardedApi.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await guardedApi.getTransactions(
            accountId: alice.account.id,
          )).valueOrNull,
          isEmpty,
        );

        final stateAfterWriteFailure = await guardedStore.readState();
        final demoAfterWriteFailure =
            (stateAfterWriteFailure['accounts']
                    as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoAfterWriteFailure['balanceMinorUnits'], 100000);
        expect(
          (stateAfterWriteFailure['transactionsByAccount']
              as Map<String, dynamic>)['NB-100001'],
          isEmpty,
        );
        expect(
          stateAfterWriteFailure['transferReceipts'] as Map<String, dynamic>,
          isEmpty,
        );
      },
    );
  });

  group('MockBankingApi multi-currency KWD end-to-end', () {
    test(
      'supports KWD 3-decimal accounts, deposits, transfers, receipts, and persistence across reopen',
      () async {
        final kwdBox = await Hive.openBox<Map>('mock_bank_kwd_state');
        final kwdConfig = MockBankConfig(
          currencyCode: 'KWD',
          initialUserBalance: Money.tryParseMajorUnits(
            '5000.000',
            currencyCode: 'KWD',
          )!,
          demoRecipientAccountId: 'NB-100001',
          demoRecipientInitialBalance: Money.tryParseMajorUnits(
            '100.250',
            currencyCode: 'KWD',
          )!,
        );
        final kwdStore = MockBankStore(box: kwdBox, config: kwdConfig);
        var kwdAccountSeq = 300001;
        var kwdEntitySeq = 0;
        final kwdApi = MockBankingApi(
          store: kwdStore,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${kwdAccountSeq++}',
          idGenerator: (prefix) => '$prefix-kwd-${++kwdEntitySeq}',
        );

        await kwdApi.initialize();

        final registerResult = await kwdApi.register(
          username: 'Fatima',
          password: 'secret123',
        );
        expect(registerResult, isA<Success<User>>());

        final initialAccount = (await kwdApi.getCurrentAccount()).valueOrNull!;
        expect(initialAccount.balance.currencyCode, 'KWD');
        expect(initialAccount.balance.fractionalDigits, 3);
        expect(initialAccount.balance.minorUnitsPerMajor, 1000);
        expect(initialAccount.balance.minorUnits, 5000000);
        expect(initialAccount.balance.toString(), 'KWD 5000.000');

        final depositAmount = Money.tryParseMajorUnits(
          '250.125',
          currencyCode: 'KWD',
        )!;
        final afterDeposit = (await kwdApi.deposit(
          amount: depositAmount,
        )).valueOrNull!;
        expect(afterDeposit.balance.minorUnits, 5250125);
        expect(afterDeposit.balance.toString(), 'KWD 5250.125');

        final transferAmount = Money.tryParseMajorUnits(
          '100.375',
          currencyCode: 'KWD',
        )!;
        final receipt = (await kwdApi.transfer(
          recipientAccountId: 'NB-100001',
          amount: transferAmount,
        )).valueOrNull!;
        expect(receipt.amount.currencyCode, 'KWD');
        expect(receipt.amount.fractionalDigits, 3);
        expect(receipt.amount.minorUnits, 100375);
        expect(receipt.amount.toString(), 'KWD 100.375');

        final senderAfterTransfer =
            (await kwdApi.getCurrentAccount()).valueOrNull!;
        expect(senderAfterTransfer.balance.minorUnits, 5149750);
        expect(senderAfterTransfer.balance.toString(), 'KWD 5149.750');

        final stateBeforeClose = await kwdStore.readState();
        final demoBeforeClose =
            (stateBeforeClose['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoBeforeClose['balanceMinorUnits'], 200625);
        expect(demoBeforeClose['currencyCode'], 'KWD');
        expect(demoBeforeClose['fractionalDigits'], 3);

        // Conserve total minor units: 5000.000 + 100.250 + 250.125 = 5350.375 KWD
        expect(5149750 + 200625, 5350375);

        await kwdBox.close();

        final reopenedBox = await Hive.openBox<Map>('mock_bank_kwd_state');
        final reopenedStore = MockBankStore(
          box: reopenedBox,
          config: kwdConfig,
        );
        final reopenedApi = MockBankingApi(
          store: reopenedStore,
          clock: () => currentUtcTime,
        );
        await reopenedApi.initialize();

        final reopenedAccount =
            (await reopenedApi.getCurrentAccount()).valueOrNull!;
        expect(reopenedAccount.balance.currencyCode, 'KWD');
        expect(reopenedAccount.balance.fractionalDigits, 3);
        expect(reopenedAccount.balance.minorUnits, 5149750);
        expect(reopenedAccount.balance.toString(), 'KWD 5149.750');

        final reopenedTxs = (await reopenedApi.getTransactions(
          accountId: initialAccount.id,
        )).valueOrNull!;
        expect(reopenedTxs, hasLength(2));
        expect(
          reopenedTxs.map((tx) => tx.amount.toString()).toList(),
          equals(['KWD 100.375', 'KWD 250.125']),
        );
        expect(
          reopenedTxs.every((tx) => tx.amount.fractionalDigits == 3),
          isTrue,
        );

        final reopenedRawState = await reopenedStore.readState();
        final reopenedDemo =
            (reopenedRawState['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(reopenedDemo['balanceMinorUnits'], 200625);
        expect(reopenedDemo['currencyCode'], 'KWD');
        expect(reopenedDemo['fractionalDigits'], 3);

        final reopenedDemoTxs =
            (reopenedRawState['transactionsByAccount']
                    as Map<String, dynamic>)['NB-100001']
                as List<dynamic>;
        expect(reopenedDemoTxs, hasLength(1));
        expect((reopenedDemoTxs.single as Map)['amountMinorUnits'], 100375);
        expect((reopenedDemoTxs.single as Map)['currencyCode'], 'KWD');
        expect((reopenedDemoTxs.single as Map)['fractionalDigits'], 3);

        final reopenedReceipt =
            (reopenedRawState['transferReceipts']
                    as Map<String, dynamic>)[receipt.transferId]
                as Map<String, dynamic>;
        expect(reopenedReceipt['amountMinorUnits'], 100375);
        expect(reopenedReceipt['currencyCode'], 'KWD');
        expect(reopenedReceipt['fractionalDigits'], 3);
      },
    );

    test(
      'reads and operates on legacy schema-v1 USD snapshot without fractionalDigits while preserving exact 2-decimal meaning',
      () async {
        final legacyBox = await Hive.openBox<Map>('mock_bank_legacy_usd_state');
        await legacyBox.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': MockBankStore.currentSchemaVersion,
          'activeSessionUserId': null,
          'users': <String, dynamic>{
            'usr-legacy-1': <String, dynamic>{
              'id': 'usr-legacy-1',
              'username': 'Alice',
              'normalizedUsername': 'alice',
              'passwordHash': HashHelper.hashPassword('secret123'),
            },
          },
          'accounts': <String, dynamic>{
            'NB-100001': <String, dynamic>{
              'id': 'NB-100001',
              'ownerUserId': MockBankConfig.demoRecipientOwnerId,
              'balanceMinorUnits': 100000,
              'currencyCode': 'USD',
            },
            'NB-200001': <String, dynamic>{
              'id': 'NB-200001',
              'ownerUserId': 'usr-legacy-1',
              'balanceMinorUnits': 500000,
              'currencyCode': 'USD',
            },
          },
          'transactionsByAccount': <String, dynamic>{
            'NB-100001': <dynamic>[],
            'NB-200001': <dynamic>[
              <String, dynamic>{
                'id': 'tx-legacy-1',
                'accountId': 'NB-200001',
                'type': 'deposit',
                'amountMinorUnits': 25050,
                'currencyCode': 'USD',
                'createdAtIso': '2026-11-18T09:00:00.000Z',
                'description': 'Deposit',
              },
            ],
          },
          'transferReceipts': <String, dynamic>{},
        });

        final legacyStore = MockBankStore(box: legacyBox, config: config);
        var legacyEntitySeq = 0;
        final legacyApi = MockBankingApi(
          store: legacyStore,
          clock: () => currentUtcTime,
          idGenerator: (prefix) => '$prefix-legacy-${++legacyEntitySeq}',
        );

        expect(await legacyApi.initialize(), Result.voidSuccess);

        final loginResult = await legacyApi.login(
          username: 'Alice',
          password: 'secret123',
        );
        expect(loginResult, isA<Success<User>>());

        final currentAccount =
            (await legacyApi.getCurrentAccount()).valueOrNull!;
        expect(currentAccount.id, 'NB-200001');
        expect(currentAccount.balance.currencyCode, 'USD');
        expect(currentAccount.balance.fractionalDigits, 2);
        expect(currentAccount.balance.minorUnits, 500000);
        expect(currentAccount.balance.toString(), 'USD 5000.00');

        final initialHistory = (await legacyApi.getTransactions(
          accountId: 'NB-200001',
        )).valueOrNull!;
        expect(initialHistory, hasLength(1));
        expect(initialHistory.single.amount.minorUnits, 25050);
        expect(initialHistory.single.amount.fractionalDigits, 2);
        expect(initialHistory.single.amount.toString(), 'USD 250.50');

        final afterDeposit = (await legacyApi.deposit(
          amount: Money.tryParseMajorUnits('100.25', currencyCode: 'USD')!,
        )).valueOrNull!;
        expect(afterDeposit.balance.minorUnits, 510025);
        expect(afterDeposit.balance.fractionalDigits, 2);
        expect(afterDeposit.balance.toString(), 'USD 5100.25');

        final transferReceipt = (await legacyApi.transfer(
          recipientAccountId: 'NB-100001',
          amount: Money.tryParseMajorUnits('50.75', currencyCode: 'USD')!,
        )).valueOrNull!;
        expect(transferReceipt.amount.minorUnits, 5075);
        expect(transferReceipt.amount.fractionalDigits, 2);
        expect(transferReceipt.amount.toString(), 'USD 50.75');

        final afterTransfer =
            (await legacyApi.getCurrentAccount()).valueOrNull!;
        expect(afterTransfer.balance.minorUnits, 504950);
        expect(afterTransfer.balance.fractionalDigits, 2);
        expect(afterTransfer.balance.toString(), 'USD 5049.50');

        final finalHistory = (await legacyApi.getTransactions(
          accountId: 'NB-200001',
        )).valueOrNull!;
        expect(finalHistory, hasLength(3));
        expect(
          finalHistory.map((tx) => tx.amount.toString()).toList(),
          equals(['USD 50.75', 'USD 100.25', 'USD 250.50']),
        );
        expect(
          finalHistory.every(
            (tx) =>
                tx.amount.currencyCode == 'USD' &&
                tx.amount.fractionalDigits == 2,
          ),
          isTrue,
        );

        final latestRawState = await legacyStore.readState();
        final demoAfter =
            (latestRawState['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoAfter['balanceMinorUnits'], 105075);
      },
    );

    test(
      'rejects currency-code mismatches and same-code precision mismatches across deposit, withdraw, and transfer without mutating state',
      () async {
        // 1. Registered currency-code mismatch (KWD amount on USD account).
        final alice = await registerUser(
          username: 'Alice',
          password: 'secret123',
        );
        final kwdAmount = Money.tryParseMajorUnits(
          '10.000',
          currencyCode: 'KWD',
        )!;
        const expectedMismatch = ValidationFailure(
          field: 'currencyCode',
          code: 'currency_mismatch',
        );

        expect(
          (await api.deposit(amount: kwdAmount)).failureOrNull,
          expectedMismatch,
        );
        expect(
          (await api.withdraw(amount: kwdAmount)).failureOrNull,
          expectedMismatch,
        );
        expect(
          (await api.transfer(
            recipientAccountId: 'NB-100001',
            amount: kwdAmount,
          )).failureOrNull,
          expectedMismatch,
        );
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance,
          usd(500000),
        );
        expect(
          (await api.getTransactions(accountId: alice.account.id)).valueOrNull,
          isEmpty,
        );

        // 2. Same-code precision mismatch (XYZ scale 3 amount on XYZ scale 2 account).
        final xyzBox = await Hive.openBox<Map>('mock_bank_xyz_state');
        final xyzConfig = MockBankConfig(
          currencyCode: 'XYZ',
          initialUserBalance: Money.fromMinorUnits(
            500000,
            currencyCode: 'XYZ',
            fractionalDigits: 2,
          ),
          demoRecipientAccountId: 'NB-100001',
          demoRecipientInitialBalance: Money.fromMinorUnits(
            100000,
            currencyCode: 'XYZ',
            fractionalDigits: 2,
          ),
        );
        final xyzStore = MockBankStore(box: xyzBox, config: xyzConfig);
        var xyzAccountSeq = 400001;
        var xyzEntitySeq = 0;
        final xyzApi = MockBankingApi(
          store: xyzStore,
          clock: () => currentUtcTime,
          accountIdGenerator: () => 'NB-${xyzAccountSeq++}',
          idGenerator: (prefix) => '$prefix-xyz-${++xyzEntitySeq}',
        );

        await xyzApi.initialize();
        await xyzApi.register(username: 'Bob', password: 'secret123');
        final bobAccount = (await xyzApi.getCurrentAccount()).valueOrNull!;
        expect(bobAccount.balance.currencyCode, 'XYZ');
        expect(bobAccount.balance.fractionalDigits, 2);

        final xyzScale3Amount = Money.fromMinorUnits(
          1000,
          currencyCode: 'XYZ',
          fractionalDigits: 3,
        );

        expect(
          (await xyzApi.deposit(amount: xyzScale3Amount)).failureOrNull,
          expectedMismatch,
        );
        expect(
          (await xyzApi.withdraw(amount: xyzScale3Amount)).failureOrNull,
          expectedMismatch,
        );
        expect(
          (await xyzApi.transfer(
            recipientAccountId: 'NB-100001',
            amount: xyzScale3Amount,
          )).failureOrNull,
          expectedMismatch,
        );

        final bobAfter = (await xyzApi.getCurrentAccount()).valueOrNull!;
        expect(bobAfter.balance.minorUnits, 500000);
        expect(bobAfter.balance.fractionalDigits, 2);
        expect(
          (await xyzApi.getTransactions(accountId: bobAccount.id)).valueOrNull,
          isEmpty,
        );
        final xyzState = await xyzStore.readState();
        expect(
          ((xyzState['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          100000,
        );
      },
    );

    test(
      'supports email registration, normalization, duplicate_email conflict, and email login',
      () async {
        final invalidEmail = await api.register(
          email: 'not-an-email',
          password: 'secret123',
        );
        expect(
          invalidEmail.failureOrNull,
          const ValidationFailure(field: 'email', code: 'invalid'),
        );

        final registered = await api.register(
          email: '  Alice@Example.COM  ',
          username: 'Alice',
          password: 'secret123',
        );
        final alice = registered.valueOrNull!;
        expect(alice.email, 'Alice@Example.COM');
        expect(alice.username, 'Alice');

        final duplicate = await api.register(
          email: 'alice@example.com',
          password: 'anotherPassword',
        );
        expect(
          duplicate.failureOrNull,
          const ConflictFailure(resource: 'user', code: 'duplicate_email'),
        );

        await api.logout();

        final loggedIn = await api.login(
          email: '  ALICE@example.com ',
          password: 'secret123',
        );
        expect(loggedIn.valueOrNull, equals(alice));
      },
    );

    test(
      'loads legacy username-only Hive user record without fabricating an email',
      () async {
        final seededState = await store.readState();
        final accounts = Map<String, dynamic>.from(
          seededState['accounts'] as Map<String, dynamic>,
        );
        accounts['NB-200001'] = <String, dynamic>{
          'id': 'NB-200001',
          'ownerUserId': 'usr-legacy',
          'balanceMinorUnits': 500000,
          'currencyCode': 'USD',
        };
        final transactionsByAccount = Map<String, dynamic>.from(
          seededState['transactionsByAccount'] as Map<String, dynamic>,
        );
        transactionsByAccount['NB-200001'] = <dynamic>[];

        await box.put(MockBankStore.stateKey, <String, dynamic>{
          ...seededState,
          'users': <String, dynamic>{
            'usr-legacy': <String, dynamic>{
              'id': 'usr-legacy',
              'username': 'LegacyAlice',
              'normalizedUsername': 'legacyalice',
              'passwordHash': 'legacy-hash',
            },
          },
          'accounts': accounts,
          'transactionsByAccount': transactionsByAccount,
          'activeSessionUserId': 'usr-legacy',
        });

        final legacyStore = MockBankStore(box: box, config: store.config);
        final legacyApi = MockBankingApi(store: legacyStore);
        await legacyApi.initialize();

        final currentUser = (await legacyApi.getCurrentUser()).valueOrNull!;
        expect(currentUser.id, 'usr-legacy');
        expect(currentUser.email, isNull);
        expect(currentUser.username, 'LegacyAlice');
        expect(currentUser.displayIdentity, 'LegacyAlice');
      },
    );

    test(
      'idempotencyKey prevents duplicate deposit, withdraw, and transfer mutations and rejects mismatched reuse',
      () async {
        await api.register(email: 'alice@example.com', password: 'secret123');

        // Deposit idempotency
        final dep1 = await api.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'dep-key-1',
        );
        final dep2 = await api.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'dep-key-1',
        );
        expect(dep1.valueOrNull?.balance.minorUnits, 510000);
        expect(dep2.valueOrNull?.balance.minorUnits, 510000);

        // Withdraw idempotency
        final wd1 = await api.withdraw(
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
          idempotencyKey: 'wd-key-1',
        );
        final wd2 = await api.withdraw(
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
          idempotencyKey: 'wd-key-1',
        );
        expect(wd1.valueOrNull?.balance.minorUnits, 505000);
        expect(wd2.valueOrNull?.balance.minorUnits, 505000);

        // Transfer idempotency
        final tr1 = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: Money.fromMinorUnits(2500, currencyCode: 'USD'),
          idempotencyKey: 'tr-key-1',
        );
        final tr2 = await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: Money.fromMinorUnits(2500, currencyCode: 'USD'),
          idempotencyKey: 'tr-key-1',
        );
        expect(tr1.valueOrNull?.transferId, tr2.valueOrNull?.transferId);
        expect(
          (await api.getCurrentAccount()).valueOrNull?.balance.minorUnits,
          502500,
        );

        final txList = (await api.getTransactions(
          accountId: 'NB-200001',
        )).valueOrNull!;
        expect(txList, hasLength(3));

        // Same key with different amount -> conflict
        final diffAmount = await api.deposit(
          amount: Money.fromMinorUnits(20000, currencyCode: 'USD'),
          idempotencyKey: 'dep-key-1',
        );
        expect(
          diffAmount.failureOrNull,
          const ConflictFailure(
            resource: 'idempotency_key',
            code: 'idempotency_key_reused',
          ),
        );

        // Same key with different operation -> conflict
        final diffOperation = await api.withdraw(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'dep-key-1',
        );
        expect(
          diffOperation.failureOrNull,
          const ConflictFailure(
            resource: 'idempotency_key',
            code: 'idempotency_key_reused',
          ),
        );

        // Failed operation does NOT reserve key
        final failedWd = await api.withdraw(
          amount: Money.fromMinorUnits(9999999, currencyCode: 'USD'),
          idempotencyKey: 'retry-key-1',
        );
        expect(failedWd.failureOrNull, isA<InsufficientFundsFailure>());

        final retriedWd = await api.withdraw(
          amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
          idempotencyKey: 'retry-key-1',
        );
        expect(retriedWd.valueOrNull?.balance.minorUnits, 501500);
      },
    );

    test(
      'persistence failure does not cache Success and allows retry with the same idempotencyKey',
      () async {
        final failingBox = _ApiFailingWriteBox(box);
        final failingStore = MockBankStore(
          box: failingBox,
          config: store.config,
        );
        final failingApi = MockBankingApi(
          store: failingStore,
          clock: () => DateTime.utc(2026, 11, 20, 12, 0),
          accountIdGenerator: () => 'NB-300001',
          idGenerator: (prefix) => '$prefix-fail-test',
        );
        await failingApi.initialize();
        await failingApi.register(
          email: 'retry@example.com',
          password: 'secret123',
        );

        final initialAccount =
            (await failingApi.getCurrentAccount()).valueOrNull!;
        final initialBalance = initialAccount.balance.minorUnits;
        final initialTxCount = (await failingApi.getTransactions(
          accountId: initialAccount.id,
        )).valueOrNull!.length;

        // 3. Force the underlying Hive write to fail.
        failingBox.writeError = HiveError('simulated disk write failure');
        final failedDeposit = await failingApi.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'fail-retry-key',
        );

        // 4-5. StorageFailure is returned and financial state remains unchanged.
        expect(failedDeposit.failureOrNull, isA<StorageFailure>());
        expect(
          (await failingApi.getCurrentAccount())
              .valueOrNull!
              .balance
              .minorUnits,
          initialBalance,
        );
        expect(
          (await failingApi.getTransactions(
            accountId: initialAccount.id,
          )).valueOrNull!,
          hasLength(initialTxCount),
        );

        // 6-8. Restore storage and retry with the same key; succeeds once.
        failingBox.writeError = null;
        final retryDeposit = await failingApi.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'fail-retry-key',
        );
        expect(retryDeposit, isA<Success<BankAccount>>());
        expect(
          retryDeposit.valueOrNull!.balance.minorUnits,
          initialBalance + 10000,
        );
        expect(
          (await failingApi.getTransactions(
            accountId: initialAccount.id,
          )).valueOrNull!,
          hasLength(initialTxCount + 1),
        );

        // 9-10. Submitting again replays the cached Success without another mutation.
        final replayDeposit = await failingApi.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'fail-retry-key',
        );
        expect(replayDeposit, equals(retryDeposit));
        expect(
          (await failingApi.getCurrentAccount())
              .valueOrNull!
              .balance
              .minorUnits,
          initialBalance + 10000,
        );
        expect(
          (await failingApi.getTransactions(
            accountId: initialAccount.id,
          )).valueOrNull!,
          hasLength(initialTxCount + 1),
        );
      },
    );

    test(
      'concurrent duplicate requests with the same idempotencyKey execute once and different keys remain independent',
      () async {
        await api.register(
          email: 'concurrent@example.com',
          password: 'secret123',
        );

        final results = await Future.wait<Result<TransferReceipt>>(
          List<Future<Result<TransferReceipt>>>.generate(
            5,
            (_) => api.transfer(
              recipientAccountId: 'NB-100001',
              amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
              idempotencyKey: 'concurrent-tr-key',
            ),
          ),
        );

        final firstReceipt = results.first.valueOrNull!;
        for (final result in results) {
          expect(result, isA<Success<TransferReceipt>>());
          expect(result.valueOrNull, equals(firstReceipt));
        }

        final accountAfter = (await api.getCurrentAccount()).valueOrNull!;
        expect(accountAfter.balance.minorUnits, 490000);

        final txsAfter = (await api.getTransactions(
          accountId: accountAfter.id,
        )).valueOrNull!;
        expect(txsAfter, hasLength(1));

        // Different keys remain independent even when submitted concurrently.
        final independentResults = await Future.wait<Result<BankAccount>>([
          api.deposit(
            amount: Money.fromMinorUnits(2500, currencyCode: 'USD'),
            idempotencyKey: 'indep-key-1',
          ),
          api.deposit(
            amount: Money.fromMinorUnits(3500, currencyCode: 'USD'),
            idempotencyKey: 'indep-key-2',
          ),
        ]);

        expect(independentResults[0], isA<Success<BankAccount>>());
        expect(independentResults[1], isA<Success<BankAccount>>());
        expect(
          (await api.getCurrentAccount()).valueOrNull!.balance.minorUnits,
          496000,
        );
        expect(
          (await api.getTransactions(accountId: accountAfter.id)).valueOrNull!,
          hasLength(3),
        );
      },
    );
  });
}

class _ApiFailingWriteBox implements Box<Map> {
  final Box<Map> _delegate;
  Object? writeError;

  _ApiFailingWriteBox(this._delegate);

  @override
  Map? get(dynamic key, {Map? defaultValue}) =>
      _delegate.get(key, defaultValue: defaultValue);

  @override
  Future<void> put(dynamic key, Map value) async {
    final error = writeError;
    if (error != null) {
      throw error;
    }
    await _delegate.put(key, value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
