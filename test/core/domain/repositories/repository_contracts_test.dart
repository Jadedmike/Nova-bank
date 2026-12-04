import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/auth_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthRepository implements AuthRepository {
  bool _hasUsers = false;
  User? _activeUser;

  @override
  Future<Result<bool>> hasRegisteredUsers() async => Success<bool>(_hasUsers);

  @override
  Future<Result<User?>> getCurrentUser() async => Success<User?>(_activeUser);

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) async {
    _hasUsers = true;
    final user = User(id: 'usr-1', email: email, username: username);
    _activeUser = user;
    return Success<RegistrationResult>(RegistrationAuthenticated(user));
  }

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) async {
    if (!_hasUsers || email != 'alice@example.com' || password != 'secret123') {
      return const Failure<User>(
        ValidationFailure(field: 'credentials', code: 'invalid_credentials'),
      );
    }
    final user = User(id: 'usr-1', email: email);
    _activeUser = user;
    return Success<User>(user);
  }

  @override
  Future<Result<void>> logout() async {
    _activeUser = null;
    return Result.voidSuccess;
  }
}

class _FakeAccountRepository implements AccountRepository {
  BankAccount _account = BankAccount(
    id: 'NB-100001',
    ownerUserId: 'usr-1',
    accountNumber: 'NB-100001',
    balance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
  );

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async {
    return Success<AdminDepositReceipt>(
      AdminDepositReceipt(
        transactionId: 'tx-admin-1',
        accountNumber: targetAccountNumber,
        amount: amount,
        balance: _account.balance.add(amount),
        performedByUserId: 'admin-1',
        createdAt: DateTime.utc(2026, 11, 19, 15, 0),
      ),
    );
  }

  @override
  Future<Result<List<BankAccount>>> getAccounts() async {
    return Success<List<BankAccount>>(<BankAccount>[_account]);
  }

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async {
    if (accountId == _account.id) {
      return Success<BankAccount>(_account);
    }
    return Failure<BankAccount>(
      NotFoundFailure(resource: 'account', identifier: accountId),
    );
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    return Success<BankAccount>(_account);
  }

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    return Success<BankAccount?>(_account);
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) async {
    if (!amount.isPositive) {
      return const Failure<BankAccount>(
        ValidationFailure(field: 'amount', code: 'non_positive'),
      );
    }
    _account = _account.copyWith(balance: _account.balance.add(amount));
    return Success<BankAccount>(_account);
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async {
    if (amount.minorUnits > _account.balance.minorUnits) {
      return Failure<BankAccount>(
        InsufficientFundsFailure(
          requiredAmount: amount,
          availableAmount: _account.balance,
        ),
      );
    }
    _account = _account.copyWith(balance: _account.balance.subtract(amount));
    return Success<BankAccount>(_account);
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async {
    if (recipientAccountId == _account.id) {
      return const Failure<TransferReceipt>(
        ConflictFailure(resource: 'transfer', code: 'self_transfer'),
      );
    }
    _account = _account.copyWith(balance: _account.balance.subtract(amount));
    return Success<TransferReceipt>(
      TransferReceipt(
        transferId: 'tr-1',
        senderAccountId: _account.id,
        recipientAccountId: recipientAccountId,
        recipientAccountNumber: recipientAccountId,
        senderTransactionId: 'tx-1',
        recipientTransactionId: 'tx-2',
        amount: amount,
        createdAt: DateTime.utc(2026, 11, 19, 15, 0),
      ),
    );
  }
}

class _FakeTransactionRepository implements TransactionRepository {
  final List<BankTransaction> _entries;

  _FakeTransactionRepository(this._entries);

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async {
    final matching = _entries
        .where((tx) => tx.accountId == accountId)
        .toList(growable: false);
    return Success<List<BankTransaction>>(List.unmodifiable(matching));
  }

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    final matching = _entries
        .where((tx) => tx.accountId == accountId)
        .take(limit)
        .toList(growable: false);
    return Success<TransactionPage>(
      TransactionPage(items: matching, hasMore: false),
    );
  }
}

void main() {
  group('Domain repository contracts', () {
    test(
      'AuthRepository distinguishes registered users from active sessions',
      () async {
        final AuthRepository authRepository = _FakeAuthRepository();

        expect(
          await authRepository.hasRegisteredUsers(),
          const Success<bool>(false),
        );
        expect(
          await authRepository.getCurrentUser(),
          const Success<User?>(null),
        );

        final registered = await authRepository.register(
          email: 'alice@example.com',
          password: 'secret123',
        );
        expect(
          registered,
          Success<RegistrationResult>(
            RegistrationAuthenticated(
              User(id: 'usr-1', email: 'alice@example.com'),
            ),
          ),
        );
        expect(
          await authRepository.getCurrentUser(),
          Success<User?>(User(id: 'usr-1', email: 'alice@example.com')),
        );

        final loggedOut = await authRepository.logout();
        expect(loggedOut, Result.voidSuccess);

        // Users still exist after logout, but there is no active session.
        expect(
          await authRepository.hasRegisteredUsers(),
          const Success<bool>(true),
        );
        expect(
          await authRepository.getCurrentUser(),
          const Success<User?>(null),
        );

        final loggedIn = await authRepository.login(
          email: 'alice@example.com',
          password: 'secret123',
        );
        expect(
          loggedIn,
          Success<User>(User(id: 'usr-1', email: 'alice@example.com')),
        );
      },
    );

    test(
      'AccountRepository uses Result, BankAccount, Money, and TransferReceipt',
      () async {
        final AccountRepository accountRepository = _FakeAccountRepository();

        final initial = await accountRepository.getCurrentAccount();
        expect(
          initial.valueOrNull?.balance,
          Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );

        final deposited = await accountRepository.deposit(
          amount: Money.fromMinorUnits(25000, currencyCode: 'USD'),
          idempotencyKey: 'dep-1',
        );
        expect(deposited.valueOrNull?.balance.minorUnits, 525000);

        final withdrawn = await accountRepository.withdraw(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
          idempotencyKey: 'wd-1',
        );
        expect(withdrawn.valueOrNull?.balance.minorUnits, 515000);

        final failedWithdraw = await accountRepository.withdraw(
          amount: Money.fromMinorUnits(900000, currencyCode: 'USD'),
          idempotencyKey: 'wd-2',
        );
        expect(failedWithdraw.failureOrNull, isA<InsufficientFundsFailure>());

        final transferred = await accountRepository.transfer(
          recipientAccountId: 'NB-200002',
          amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
          idempotencyKey: 'tr-1',
        );
        expect(transferred, isA<Success<TransferReceipt>>());
        expect(transferred.valueOrNull?.recipientAccountId, 'NB-200002');
        expect(
          transferred.valueOrNull?.amount,
          Money.fromMinorUnits(15000, currencyCode: 'USD'),
        );
      },
    );

    test(
      'TransactionRepository returns Result of typed BankTransaction entities',
      () async {
        final entry = BankTransaction(
          id: 'tx-1',
          accountId: 'NB-100001',
          type: BankTransactionType.deposit,
          amount: Money.fromMinorUnits(25000, currencyCode: 'USD'),
          createdAt: DateTime.utc(2026, 11, 19, 15, 0),
          description: 'Initial deposit',
        );
        final TransactionRepository transactionRepository =
            _FakeTransactionRepository([entry]);

        final result = await transactionRepository.getTransactions(
          accountId: 'NB-100001',
        );

        expect(result, isA<Success<List<BankTransaction>>>());
        expect(result.valueOrNull, equals([entry]));
      },
    );
  });
}
