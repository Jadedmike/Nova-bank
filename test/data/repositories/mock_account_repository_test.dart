import 'dart:typed_data';

import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_account_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _SpyMockBankingApi implements MockBankingApi {
  final List<String> calls = <String>[];
  Money? lastAmount;
  String? lastRecipientAccountId;
  String? lastIdempotencyKey;

  Result<BankAccount?> getCurrentAccountResult = const Failure<BankAccount?>(
    UnauthenticatedFailure(code: 'session_required'),
  );
  Result<BankAccount> depositResult = const Failure<BankAccount>(
    UnauthenticatedFailure(code: 'session_required'),
  );
  Result<BankAccount> withdrawResult = const Failure<BankAccount>(
    UnauthenticatedFailure(code: 'session_required'),
  );
  Result<TransferReceipt> transferResult = const Failure<TransferReceipt>(
    UnauthenticatedFailure(code: 'session_required'),
  );

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    calls.add('getCurrentAccount');
    return getCurrentAccountResult;
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    String? idempotencyKey,
  }) async {
    calls.add('deposit');
    lastAmount = amount;
    lastIdempotencyKey = idempotencyKey;
    return depositResult;
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    String? idempotencyKey,
  }) async {
    calls.add('withdraw');
    lastAmount = amount;
    lastIdempotencyKey = idempotencyKey;
    return withdrawResult;
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    String? idempotencyKey,
  }) async {
    calls.add('transfer');
    lastRecipientAccountId = recipientAccountId;
    lastAmount = amount;
    lastIdempotencyKey = idempotencyKey;
    return transferResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  group('MockAccountRepository delegation', () {
    late _SpyMockBankingApi spyApi;
    late AccountRepository repository;

    setUp(() {
      spyApi = _SpyMockBankingApi();
      repository = MockAccountRepository(api: spyApi);
    });

    test(
      'getCurrentAccount invokes API once and returns Success/Failure unchanged',
      () async {
        final expectedSuccess = Success<BankAccount?>(
          BankAccount(
            id: 'NB-200001',
            ownerUserId: 'usr-1',
            balance: usd(500000),
          ),
        );
        spyApi.getCurrentAccountResult = expectedSuccess;

        final successResult = await repository.getCurrentAccount();

        expect(spyApi.calls, equals(['getCurrentAccount']));
        expect(identical(successResult, expectedSuccess), isTrue);

        const expectedFailure = Failure<BankAccount?>(
          UnauthenticatedFailure(code: 'session_required'),
        );
        spyApi.getCurrentAccountResult = expectedFailure;

        final failureResult = await repository.getCurrentAccount();

        expect(
          spyApi.calls,
          equals(['getCurrentAccount', 'getCurrentAccount']),
        );
        expect(identical(failureResult, expectedFailure), isTrue);
      },
    );

    test(
      'deposit forwards exact Money (including non-positive amounts) without pre-validation and returns Result unchanged',
      () async {
        final depositAmount = usd(25050);
        final expectedSuccess = Success<BankAccount>(
          BankAccount(
            id: 'NB-200001',
            ownerUserId: 'usr-1',
            balance: usd(525050),
          ),
        );
        spyApi.depositResult = expectedSuccess;

        final result = await repository.deposit(
          amount: depositAmount,
          idempotencyKey: 'dep-1',
        );

        expect(spyApi.calls, equals(['deposit']));
        expect(identical(spyApi.lastAmount, depositAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'dep-1');
        expect(identical(result, expectedSuccess), isTrue);

        final invalidAmount = usd(-100);
        const expectedFailure = Failure<BankAccount>(
          ValidationFailure(field: 'amount', code: 'non_positive'),
        );
        spyApi.depositResult = expectedFailure;

        final failed = await repository.deposit(
          amount: invalidAmount,
          idempotencyKey: 'dep-2',
        );

        expect(spyApi.calls, equals(['deposit', 'deposit']));
        expect(identical(spyApi.lastAmount, invalidAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'dep-2');
        expect(identical(failed, expectedFailure), isTrue);
      },
    );

    test(
      'withdraw forwards exact Money (including zero/excessive amounts) without pre-validation and returns Result unchanged',
      () async {
        final withdrawAmount = usd(10000);
        final expectedSuccess = Success<BankAccount>(
          BankAccount(
            id: 'NB-200001',
            ownerUserId: 'usr-1',
            balance: usd(490000),
          ),
        );
        spyApi.withdrawResult = expectedSuccess;

        final result = await repository.withdraw(
          amount: withdrawAmount,
          idempotencyKey: 'wd-1',
        );

        expect(spyApi.calls, equals(['withdraw']));
        expect(identical(spyApi.lastAmount, withdrawAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'wd-1');
        expect(identical(result, expectedSuccess), isTrue);

        final zeroAmount = usd(0);
        const expectedFailure = Failure<BankAccount>(
          ValidationFailure(field: 'amount', code: 'non_positive'),
        );
        spyApi.withdrawResult = expectedFailure;

        final failed = await repository.withdraw(
          amount: zeroAmount,
          idempotencyKey: 'wd-2',
        );

        expect(spyApi.calls, equals(['withdraw', 'withdraw']));
        expect(identical(spyApi.lastAmount, zeroAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'wd-2');
        expect(identical(failed, expectedFailure), isTrue);
      },
    );

    test(
      'transfer forwards exact untrimmed recipientAccountId and Money without pre-validation and returns Result unchanged',
      () async {
        final transferAmount = usd(75000);
        final expectedSuccess = Success<TransferReceipt>(
          TransferReceipt(
            transferId: 'trf-1',
            senderAccountId: 'NB-200001',
            recipientAccountId: 'NB-100001',
            senderTransactionId: 'tx-1',
            recipientTransactionId: 'tx-2',
            amount: transferAmount,
            createdAt: DateTime.utc(2026, 11, 19, 12, 0),
          ),
        );
        spyApi.transferResult = expectedSuccess;

        final result = await repository.transfer(
          recipientAccountId: '  NB-100001  ',
          amount: transferAmount,
          idempotencyKey: 'tr-1',
        );

        expect(spyApi.calls, equals(['transfer']));
        expect(spyApi.lastRecipientAccountId, '  NB-100001  ');
        expect(identical(spyApi.lastAmount, transferAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'tr-1');
        expect(identical(result, expectedSuccess), isTrue);

        final invalidAmount = usd(-50);
        const expectedFailure = Failure<TransferReceipt>(
          ValidationFailure(field: 'recipientAccountId', code: 'empty'),
        );
        spyApi.transferResult = expectedFailure;

        final failed = await repository.transfer(
          recipientAccountId: '   ',
          amount: invalidAmount,
          idempotencyKey: 'tr-2',
        );

        expect(spyApi.calls, equals(['transfer', 'transfer']));
        expect(spyApi.lastRecipientAccountId, '   ');
        expect(identical(spyApi.lastAmount, invalidAmount), isTrue);
        expect(spyApi.lastIdempotencyKey, 'tr-2');
        expect(identical(failed, expectedFailure), isTrue);
      },
    );
  });

  group('MockAccountRepository integration with real MockBankingApi', () {
    const boxName = 'mock_account_repository_test_box';
    late Box<Map> box;
    late MockBankStore store;
    late MockBankingApi api;
    late AccountRepository repository;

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
      var accountSeq = 200001;
      var entitySeq = 0;
      api = MockBankingApi(
        store: store,
        clock: () => DateTime.utc(2026, 11, 19, 14, 0),
        accountIdGenerator: () => 'NB-${accountSeq++}',
        idGenerator: (prefix) => '$prefix-${++entitySeq}',
      );
      await api.initialize();
      repository = MockAccountRepository(api: api);
    });

    tearDown(() async {
      if (Hive.isBoxOpen(boxName)) {
        await box.clear();
        await box.close();
      }
      await Hive.close();
    });

    test(
      'executes unauthenticated guard, initial balance read, deposit, withdrawal, transfer, and rollback on invalid operations',
      () async {
        // 1. Unauthenticated account operations return UnauthenticatedFailure.
        expect(
          (await repository.getCurrentAccount()).failureOrNull,
          const UnauthenticatedFailure(code: 'session_required'),
        );
        expect(
          (await repository.deposit(
            amount: usd(1000),
            idempotencyKey: 'unauth-dep-1',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'session_required'),
        );
        expect(
          (await repository.withdraw(
            amount: usd(1000),
            idempotencyKey: 'unauth-wd-1',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'session_required'),
        );
        expect(
          (await repository.transfer(
            recipientAccountId: 'NB-100001',
            amount: usd(1000),
            idempotencyKey: 'unauth-tr-1',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'session_required'),
        );

        // 2. Register a user and verify initial account balance.
        final registerResult = await api.register(
          email: 'alice@example.com',
          password: 'secret123',
        );
        expect(registerResult, isA<Success<User>>());
        final alice = registerResult.valueOrNull!;

        final initialAccountResult = await repository.getCurrentAccount();
        expect(initialAccountResult, isA<Success<BankAccount?>>());
        final initialAccount = initialAccountResult.valueOrNull!;
        expect(initialAccount.id, 'NB-200001');
        expect(initialAccount.ownerUserId, alice.id);
        expect(initialAccount.balance, usd(500000));

        // 3. Deposit a valid amount and verify the returned balance.
        final depositResult = await repository.deposit(
          amount: usd(25075),
          idempotencyKey: 'dep-1',
        );
        expect(depositResult, isA<Success<BankAccount>>());
        expect(depositResult.valueOrNull!.balance, usd(525075));

        // 4. Withdraw a valid amount and verify the returned balance.
        final withdrawResult = await repository.withdraw(
          amount: usd(120000),
          idempotencyKey: 'wd-1',
        );
        expect(withdrawResult, isA<Success<BankAccount>>());
        expect(withdrawResult.valueOrNull!.balance, usd(405075));

        // 5. Attempt an excessive withdrawal and verify failure and unchanged balance.
        final excessiveWithdraw = await repository.withdraw(
          amount: usd(900000),
          idempotencyKey: 'wd-2',
        );
        expect(
          excessiveWithdraw.failureOrNull,
          InsufficientFundsFailure(
            requiredAmount: usd(900000),
            availableAmount: usd(405075),
          ),
        );
        expect(
          (await repository.getCurrentAccount()).valueOrNull!.balance,
          usd(405075),
        );

        // 6. Transfer to the seeded demo recipient and verify sender balance, receipt, and recipient balance.
        final transferResult = await repository.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(55075),
          idempotencyKey: 'tr-1',
        );
        expect(transferResult, isA<Success<TransferReceipt>>());
        final receipt = transferResult.valueOrNull!;
        expect(receipt.senderAccountId, 'NB-200001');
        expect(receipt.recipientAccountId, 'NB-100001');
        expect(receipt.amount, usd(55075));

        final senderAfterTransfer =
            (await repository.getCurrentAccount()).valueOrNull!;
        expect(senderAfterTransfer.balance, usd(350000));

        final stateAfterTransfer = await store.readState();
        final demoAfterTransfer =
            (stateAfterTransfer['accounts']
                    as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoAfterTransfer['balanceMinorUnits'], 155075);

        // 7. Invalid transfer attempts (self-transfer, missing recipient, insufficient funds) leave both balances untouched.
        final selfTransfer = await repository.transfer(
          recipientAccountId: 'NB-200001',
          amount: usd(1000),
          idempotencyKey: 'tr-2',
        );
        expect(
          selfTransfer.failureOrNull,
          const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
        );

        final missingRecipient = await repository.transfer(
          recipientAccountId: 'NB-999999',
          amount: usd(1000),
          idempotencyKey: 'tr-3',
        );
        expect(
          missingRecipient.failureOrNull,
          const NotFoundFailure(
            resource: 'recipient_account',
            identifier: 'NB-999999',
          ),
        );

        final insufficientTransfer = await repository.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(999999),
          idempotencyKey: 'tr-4',
        );
        expect(
          insufficientTransfer.failureOrNull,
          InsufficientFundsFailure(
            requiredAmount: usd(999999),
            availableAmount: usd(350000),
          ),
        );

        expect(
          (await repository.getCurrentAccount()).valueOrNull!.balance,
          usd(350000),
        );
        final finalState = await store.readState();
        final finalDemo =
            (finalState['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(finalDemo['balanceMinorUnits'], 155075);
      },
    );
  });
}
