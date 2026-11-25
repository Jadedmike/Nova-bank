import 'dart:async';
import 'dart:io';

import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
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
  Object? nextError;
  String? lastAccountId;
  String? lastCurrencyCode;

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

  group('SupabaseAccountRepository unavailable mutations', () {
    test(
      'deposit, withdraw, and transfer return Failure(UnexpectedFailure(RemoteBackendUnavailableException)) without invoking datasource',
      () async {
        final amount = Money.fromMinorUnits(1000, currencyCode: 'USD');

        final depositResult = await repository.deposit(
          amount: amount,
          idempotencyKey: 'dep-1',
        );
        final withdrawResult = await repository.withdraw(
          amount: amount,
          idempotencyKey: 'wd-1',
        );
        final transferResult = await repository.transfer(
          recipientAccountId: 'NB-100001',
          amount: amount,
          idempotencyKey: 'tr-1',
        );

        expect(depositResult, isA<Failure<BankAccount>>());
        expect(withdrawResult, isA<Failure<BankAccount>>());
        expect(transferResult, isA<Failure<TransferReceipt>>());

        for (final failure in <BankingFailure?>[
          depositResult.failureOrNull,
          withdrawResult.failureOrNull,
          transferResult.failureOrNull,
        ]) {
          expect(
            failure,
            isA<UnexpectedFailure>().having(
              (f) => f.cause,
              'cause',
              isA<RemoteBackendUnavailableException>(),
            ),
          );
        }

        expect(fakeDataSource.calls, isEmpty);
      },
    );
  });
}
