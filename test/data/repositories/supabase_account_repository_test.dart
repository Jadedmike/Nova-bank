import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_account_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_account_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeAccountDataSource implements SupabaseAccountDataSource {
  final List<String> calls = <String>[];
  List<RemoteBankAccountRecord> accountsToReturn =
      const <RemoteBankAccountRecord>[];
  RemoteBankAccountRecord? accountByIdToReturn;
  RemoteBankAccountRecord? provisionedToReturn;
  bool isAdminToReturn = false;
  RemoteAdminDepositReceiptRecord? adminDepositToReturn;
  RemoteWithdrawalResultRecord? withdrawalToReturn;
  RemoteTransferReceiptRecord? transferToReturn;
  Object? nextError;
  String? lastAccountId;
  String? lastCurrencyCode;
  String? lastTargetAccountNumber;
  String? lastIdempotencyKey;
  int? lastAmountMinorUnits;

  @override
  Future<bool> isCurrentUserAdmin() async {
    calls.add('isCurrentUserAdmin');
    if (nextError != null) {
      throw nextError!;
    }
    return isAdminToReturn;
  }

  @override
  Future<RemoteAdminDepositReceiptRecord> adminDeposit({
    required String targetAccountNumber,
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? description,
  }) async {
    calls.add('adminDeposit');
    lastTargetAccountNumber = targetAccountNumber;
    lastAmountMinorUnits = amountMinorUnits;
    lastCurrencyCode = currencyCode;
    lastIdempotencyKey = idempotencyKey;
    if (nextError != null) {
      throw nextError!;
    }
    return adminDepositToReturn!;
  }

  @override
  Future<RemoteWithdrawalResultRecord> withdrawFunds({
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? accountId,
    String? description,
  }) async {
    calls.add('withdrawFunds');
    lastAmountMinorUnits = amountMinorUnits;
    lastCurrencyCode = currencyCode;
    lastIdempotencyKey = idempotencyKey;
    if (nextError != null) {
      throw nextError!;
    }
    return withdrawalToReturn!;
  }

  @override
  Future<RemoteTransferReceiptRecord> transferFunds({
    required String recipientAccountNumber,
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? senderAccountId,
    String? description,
  }) async {
    calls.add('transferFunds');
    lastTargetAccountNumber = recipientAccountNumber;
    lastAmountMinorUnits = amountMinorUnits;
    lastCurrencyCode = currencyCode;
    lastIdempotencyKey = idempotencyKey;
    if (nextError != null) {
      throw nextError!;
    }
    return transferToReturn!;
  }

  @override
  Future<List<RemoteBankAccountRecord>> getAccounts() async {
    calls.add('getAccounts');
    if (nextError != null) {
      throw nextError!;
    }
    return accountsToReturn;
  }

  @override
  Future<RemoteBankAccountRecord?> getAccountById({
    required String accountId,
  }) async {
    calls.add('getAccountById');
    lastAccountId = accountId;
    if (nextError != null) {
      throw nextError!;
    }
    return accountByIdToReturn;
  }

  @override
  Future<RemoteBankAccountRecord> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    calls.add('provisionPrimaryAccount');
    lastCurrencyCode = currencyCode;
    if (nextError != null) {
      throw nextError!;
    }
    return provisionedToReturn!;
  }
}

RemoteBankAccountRecord _record({
  String id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  String accountNumber = 'NB-12345678',
  int balanceMinorUnits = 50000,
  bool isPrimary = true,
  BankAccountStatus status = BankAccountStatus.active,
}) {
  return RemoteBankAccountRecord(
    id: id,
    ownerUserId: '11111111-1111-4111-8111-111111111111',
    accountNumber: accountNumber,
    currencyCode: 'USD',
    fractionalDigits: 2,
    balanceMinorUnits: balanceMinorUnits,
    status: status,
    isPrimary: isPrimary,
    createdAt: DateTime.utc(2026, 11, 25, 10, 0),
    updatedAt: DateTime.utc(2026, 11, 25, 10, 0),
  );
}

void main() {
  late _FakeAccountDataSource fakeDataSource;
  late SupabaseAccountRepository repository;

  setUp(() {
    fakeDataSource = _FakeAccountDataSource();
    repository = SupabaseAccountRepository(dataSource: fakeDataSource);
  });

  group('SupabaseAccountRepository reads & provisioning', () {
    test('getAccounts returns mapped list and empty list', () async {
      fakeDataSource.accountsToReturn = const <RemoteBankAccountRecord>[];
      final emptyResult = await repository.getAccounts();
      expect(emptyResult, isA<Success<List<BankAccount>>>());
      expect(emptyResult.valueOrNull, isEmpty);

      final primary = _record(
        id: 'acc-primary',
        accountNumber: 'NB-11111111',
        balanceMinorUnits: 12000,
        isPrimary: true,
      );
      final secondary = _record(
        id: 'acc-secondary',
        accountNumber: 'NB-22222222',
        balanceMinorUnits: 34000,
        isPrimary: false,
        status: BankAccountStatus.frozen,
      );
      fakeDataSource.accountsToReturn = <RemoteBankAccountRecord>[
        primary,
        secondary,
      ];

      final listResult = await repository.getAccounts();
      expect(listResult.valueOrNull, hasLength(2));
      expect(listResult.valueOrNull![0].accountNumber, 'NB-11111111');
      expect(listResult.valueOrNull![1].status, BankAccountStatus.frozen);
    });

    test(
      'getCurrentAccount selects first account or null when empty',
      () async {
        fakeDataSource.accountsToReturn = const <RemoteBankAccountRecord>[];
        final empty = await repository.getCurrentAccount();
        expect(empty, const Success<BankAccount?>(null));

        fakeDataSource.accountsToReturn = <RemoteBankAccountRecord>[
          _record(id: 'acc-primary', accountNumber: 'NB-11111111'),
          _record(
            id: 'acc-secondary',
            accountNumber: 'NB-22222222',
            isPrimary: false,
          ),
        ];
        final current = await repository.getCurrentAccount();
        expect(current.valueOrNull?.id, 'acc-primary');
        expect(current.valueOrNull?.accountNumber, 'NB-11111111');
      },
    );

    test(
      'getAccountById validates input, returns found account, and maps null to NotFoundFailure',
      () async {
        final blank = await repository.getAccountById(accountId: '   ');
        expect(
          blank.failureOrNull,
          const ValidationFailure(field: 'accountId', code: 'empty'),
        );
        expect(fakeDataSource.calls, isEmpty);

        fakeDataSource.accountByIdToReturn = _record(id: 'acc-1');
        final found = await repository.getAccountById(accountId: ' acc-1 ');
        expect(found.valueOrNull?.id, 'acc-1');
        expect(fakeDataSource.lastAccountId, 'acc-1');

        fakeDataSource.accountByIdToReturn = null;
        final missing = await repository.getAccountById(accountId: 'acc-other');
        expect(
          missing.failureOrNull,
          const NotFoundFailure(resource: 'account', identifier: 'acc-other'),
        );
      },
    );

    test(
      'provisionPrimaryAccount returns mapped zero-balance domain account',
      () async {
        fakeDataSource.provisionedToReturn = _record(
          id: 'acc-new',
          accountNumber: 'NB-87654321',
          balanceMinorUnits: 0,
        );

        final result = await repository.provisionPrimaryAccount(
          currencyCode: 'USD',
        );
        expect(result, isA<Success<BankAccount>>());
        expect(result.valueOrNull!.id, 'acc-new');
        expect(result.valueOrNull!.accountNumber, 'NB-87654321');
        expect(result.valueOrNull!.balance, Money.zero(currencyCode: 'USD'));
        expect(fakeDataSource.lastCurrencyCode, 'USD');
      },
    );

    test(
      'maps RPC, database, auth refresh, network, timeout, and format exceptions',
      () async {
        final cases = <({Object error, Matcher matcher})>[
          (
            error: const supabase.PostgrestException(
              message: 'Authentication required',
              code: '28000',
              details: 'unauthenticated',
            ),
            matcher: equals(
              const UnauthenticatedFailure(code: 'session_expired'),
            ),
          ),
          (
            error: const supabase.PostgrestException(
              message: 'User profile not found',
              code: 'P0002',
              details: 'profile_not_found',
            ),
            matcher: equals(const NotFoundFailure(resource: 'profile')),
          ),
          (
            error: const supabase.PostgrestException(
              message: 'Unsupported currency code',
              code: '22023',
              details: 'unsupported_currency',
            ),
            matcher: equals(
              const ValidationFailure(field: 'currencyCode', code: 'invalid'),
            ),
          ),
          (
            error: const supabase.PostgrestException(
              message: 'Conflict',
              code: '23505',
              details: 'primary_account_currency_conflict',
            ),
            matcher: equals(
              const ConflictFailure(
                resource: 'account',
                code: 'primary_account_currency_conflict',
              ),
            ),
          ),
          (
            error: const supabase.PostgrestException(
              message: 'permission denied',
              code: '42501',
            ),
            matcher: equals(
              const UnauthorizedFailure(
                resource: 'provision_primary_account',
                action: 'database',
              ),
            ),
          ),
          (
            error: supabase.AuthSessionMissingException(),
            matcher: equals(
              const UnauthenticatedFailure(code: 'session_expired'),
            ),
          ),
          (
            error: supabase.AuthRetryableFetchException(message: 'Offline'),
            matcher: isA<NetworkFailure>(),
          ),
          (
            error: const SocketException('No internet'),
            matcher: isA<NetworkFailure>(),
          ),
          (
            error: TimeoutException('Timed out'),
            matcher: isA<TimeoutFailure>(),
          ),
          (
            error: const FormatException('Malformed row'),
            matcher: isA<UnexpectedFailure>(),
          ),
        ];

        for (final testCase in cases) {
          fakeDataSource.nextError = testCase.error;
          final result = await repository.provisionPrimaryAccount();
          expect(result.failureOrNull, testCase.matcher);
        }
      },
    );

    test('does not swallow Dart Error programming defects', () async {
      fakeDataSource.nextError = StateError('programming defect');
      await expectLater(repository.getAccounts(), throwsStateError);
    });
  });

  group('SupabaseAccountRepository financial RPCs & admin capability', () {
    const validUuid = '33333333-3333-4333-8333-333333333301';

    test('isCurrentUserAdmin forwards RPC result and maps errors', () async {
      fakeDataSource.isAdminToReturn = true;
      expect((await repository.isCurrentUserAdmin()).valueOrNull, isTrue);

      fakeDataSource.nextError = supabase.AuthSessionMissingException();
      expect(
        (await repository.isCurrentUserAdmin()).failureOrNull,
        const UnauthenticatedFailure(code: 'session_expired'),
      );
    });

    test(
      'ordinary deposit() is rejected as admin_required without invoking datasource',
      () async {
        final result = await repository.deposit(
          amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(
          result.failureOrNull,
          const UnauthorizedFailure(
            resource: 'deposit',
            action: 'admin_required',
          ),
        );
        expect(fakeDataSource.calls, isEmpty);
      },
    );

    test(
      'adminDeposit validates inputs, returns AdminDepositReceipt, forwards exact idempotencyKey, and maps SQL errors',
      () async {
        final now = DateTime.utc(2026, 11, 26, 12, 0);
        fakeDataSource.adminDepositToReturn = RemoteAdminDepositReceiptRecord(
          transactionId: 'tx-dep-1',
          accountNumber: 'NB-900002',
          amountMinorUnits: 12500,
          balanceMinorUnits: 62500,
          currencyCode: 'USD',
          fractionalDigits: 2,
          performedByUserId: '10000000-0000-4000-8000-000000000001',
          createdAt: now,
        );

        final result = await repository.adminDeposit(
          targetAccountNumber: ' nb-900002 ',
          amount: Money.fromMinorUnits(12500, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(result, isA<Success<AdminDepositReceipt>>());
        final receipt = result.valueOrNull!;
        expect(receipt.transactionId, 'tx-dep-1');
        expect(receipt.accountNumber, 'NB-900002');
        expect(receipt.amount.minorUnits, 12500);
        expect(receipt.balance.minorUnits, 62500);
        expect(fakeDataSource.lastTargetAccountNumber, 'NB-900002');
        expect(fakeDataSource.lastIdempotencyKey, validUuid);

        // SQL 42501 admin_required -> UnauthorizedFailure(action: 'admin_required')
        fakeDataSource.nextError = const supabase.PostgrestException(
          message: 'Admin authorization required',
          code: '42501',
          details: 'admin_required',
        );
        final denied = await repository.adminDeposit(
          targetAccountNumber: 'NB-900002',
          amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(
          denied.failureOrNull,
          const UnauthorizedFailure(
            resource: 'admin_deposit',
            action: 'admin_required',
          ),
        );

        // SQL 23505 idempotency_key_reused -> ConflictFailure
        fakeDataSource.nextError = const supabase.PostgrestException(
          message: 'Idempotency key reused',
          code: '23505',
          details: 'idempotency_key_reused',
        );
        final reused = await repository.adminDeposit(
          targetAccountNumber: 'NB-900002',
          amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(
          reused.failureOrNull,
          const ConflictFailure(
            resource: 'admin_deposit',
            code: 'idempotency_key_reused',
          ),
        );
      },
    );

    test(
      'withdraw maps updated BankAccount and maps P0001 insufficient_funds with HINT balance',
      () async {
        final now = DateTime.utc(2026, 11, 26, 12, 0);
        fakeDataSource.withdrawalToReturn = RemoteWithdrawalResultRecord(
          transactionId: 'tx-wd-1',
          accountId: 'a2000000-0000-4000-8000-000000000002',
          accountNumber: 'NB-900002',
          amountMinorUnits: 5000,
          balanceMinorUnits: 45000,
          currencyCode: 'USD',
          fractionalDigits: 2,
          performedByUserId: '20000000-0000-4000-8000-000000000002',
          createdAt: now,
        );

        final ok = await repository.withdraw(
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(ok.valueOrNull!.balance.minorUnits, 45000);
        expect(ok.valueOrNull!.accountNumber, 'NB-900002');
        expect(fakeDataSource.lastIdempotencyKey, validUuid);

        fakeDataSource.nextError = const supabase.PostgrestException(
          message: 'Insufficient funds',
          code: 'P0001',
          details: 'insufficient_funds',
          hint: '2000',
        );
        final insufficient = await repository.withdraw(
          amount: Money.fromMinorUnits(8000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        expect(
          insufficient.failureOrNull,
          InsufficientFundsFailure(
            requiredAmount: Money.fromMinorUnits(8000, currencyCode: 'USD'),
            availableAmount: Money.fromMinorUnits(2000, currencyCode: 'USD'),
          ),
        );
      },
    );

    test(
      'transfer maps TransferReceipt with null recipientAccountId and real recipientAccountNumber and maps SQL errors',
      () async {
        final now = DateTime.utc(2026, 11, 26, 12, 0);
        fakeDataSource.transferToReturn = RemoteTransferReceiptRecord(
          transferId: 'tr-1',
          senderAccountId: 'a2000000-0000-4000-8000-000000000002',
          senderAccountNumber: 'NB-900002',
          recipientAccountNumber: 'NB-900003',
          senderTransactionId: 'tx-debit-1',
          recipientTransactionId: 'tx-credit-1',
          amountMinorUnits: 15000,
          senderBalanceMinorUnits: 35000,
          currencyCode: 'USD',
          fractionalDigits: 2,
          performedByUserId: '20000000-0000-4000-8000-000000000002',
          createdAt: now,
        );

        final ok = await repository.transfer(
          recipientAccountId: 'nb-900003',
          amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
          idempotencyKey: validUuid,
        );
        final receipt = ok.valueOrNull!;
        expect(receipt.transferId, 'tr-1');
        expect(receipt.recipientAccountId, isNull);
        expect(receipt.recipientAccountNumber, 'NB-900003');
        expect(receipt.amount.minorUnits, 15000);
        expect(fakeDataSource.lastTargetAccountNumber, 'NB-900003');
        expect(fakeDataSource.lastIdempotencyKey, validUuid);

        fakeDataSource.nextError = const supabase.PostgrestException(
          message: 'Cannot transfer to the same account',
          code: '23505',
          details: 'self_transfer',
        );
        expect(
          (await repository.transfer(
            recipientAccountId: 'NB-900002',
            amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
            idempotencyKey: validUuid,
          )).failureOrNull,
          const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
        );

        fakeDataSource.nextError = const supabase.PostgrestException(
          message: 'Recipient account not found',
          code: 'P0002',
          details: 'recipient_account_not_found',
        );
        expect(
          (await repository.transfer(
            recipientAccountId: 'NB-999999',
            amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
            idempotencyKey: validUuid,
          )).failureOrNull,
          const NotFoundFailure(resource: 'recipient_account'),
        );
      },
    );
  });
}
