import 'dart:math';

import 'package:hive/hive.dart';

import '../../core/domain/currency_metadata.dart';
import '../../core/domain/entities/bank_account.dart';
import '../../core/domain/entities/bank_transaction.dart';
import '../../core/domain/entities/transaction_pagination.dart';
import '../../core/domain/entities/transfer_receipt.dart';
import '../../core/domain/entities/user.dart';
import '../../core/domain/entities/virtual_card.dart';
import '../../core/domain/money.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../../core/utils/account_id_generator.dart';
import '../../core/utils/hash_helper.dart';
import '../../core/utils/validators.dart';
import 'mock_bank_store.dart';

/// Clock callback providing timestamps for ledger records and receipts.
typedef Clock = DateTime Function();

/// Generator callback creating candidate account IDs.
typedef AccountIdGeneratorFn = String Function();

/// Generator callback creating unique entity IDs for a given [prefix].
typedef EntityIdGeneratorFn = String Function(String prefix);

class _IdempotencyRecord {
  final String operation;
  final String fingerprint;
  final Result<Object?> result;

  const _IdempotencyRecord({
    required this.operation,
    required this.fingerprint,
    required this.result,
  });
}

/// Simulated persistent banking API backed by [MockBankStore].
///
/// Security & idempotency notes:
/// - This class simulates multi-user authentication, session ownership, and
///   double-entry transfers for portfolio/demo usage. It reuses
///   [HashHelper.hashPassword] (unsalted SHA-256) strictly for local simulation,
///   which is NOT production-grade password storage; real deployments must verify
///   credentials server-side using a salted memory-hard KDF (e.g., Argon2id).
/// - In-memory idempotency deduplication ([_idempotencyCache]) prevents
///   duplicate mutations for repeated retries within the active app process
///   without altering the Hive v1 schema; it does not persist across restarts.
class MockBankingApi {
  static const int _maxIdGenerationAttempts = 128;

  final MockBankStore _store;
  final Clock _clock;
  final AccountIdGeneratorFn _accountIdGenerator;
  final EntityIdGeneratorFn? _idGenerator;

  final Map<String, _IdempotencyRecord> _idempotencyCache =
      <String, _IdempotencyRecord>{};
  int _sequence = 0;

  /// Creates a [MockBankingApi] over [store] with optional injectable [clock],
  /// [accountIdGenerator], and [idGenerator] for deterministic testing.
  MockBankingApi({
    required MockBankStore store,
    Clock? clock,
    AccountIdGeneratorFn? accountIdGenerator,
    EntityIdGeneratorFn? idGenerator,
  }) : _store = store,
       _clock = clock ?? _defaultUtcClock,
       _accountIdGenerator = accountIdGenerator ?? AccountIdGenerator.generate,
       _idGenerator = idGenerator;

  static DateTime _defaultUtcClock() => DateTime.now().toUtc();

  String _nextEntityId(String prefix) {
    final customGenerator = _idGenerator;
    if (customGenerator != null) {
      return customGenerator(prefix);
    }
    _sequence += 1;
    return '$prefix-${_clock().microsecondsSinceEpoch}-$_sequence';
  }

  /// Ensures the underlying [MockBankStore] is initialized and demo data is
  /// seeded.
  Future<Result<void>> initialize() {
    return _guard<void>('initialize', () async {
      await _store.initialize();
      return Result.voidSuccess;
    });
  }

  /// Returns whether at least one user has registered (excluding the seeded
  /// system demo recipient account).
  Future<Result<bool>> hasRegisteredUsers() {
    return _guard<bool>('has_registered_users', () async {
      final state = await _store.readState();
      final users = state['users'] as Map<String, dynamic>;
      return Success<bool>(users.isNotEmpty);
    });
  }

  /// Returns the currently authenticated [User], or `null` if no valid session
  /// is active.
  Future<Result<User?>> getCurrentUser() {
    return _guard<User?>('get_current_user', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Success<User?>(null);
      }

      final users = state['users'] as Map<String, dynamic>;
      final rawUser = users[sessionUserId] as Map<String, dynamic>;
      return Success<User?>(_decodeUser(rawUser));
    });
  }

  /// Registers a new user with unique case-insensitive [email] and/or
  /// [username], creates their initial [BankAccount], and activates their
  /// session.
  Future<Result<User>> register({
    String? email,
    String? username,
    required String password,
  }) {
    return _guard<User>('register', () async {
      final validationFailure = _validateAuthCredentials(
        email: email,
        username: username,
        password: password,
      );
      if (validationFailure != null) {
        return Failure<User>(validationFailure);
      }

      final trimmedEmail = email?.trim();
      final normalizedEmail = trimmedEmail != null
          ? Validators.normalizeEmail(trimmedEmail)
          : null;
      final trimmedUsername = username?.trim();
      final normalizedUsername = trimmedUsername?.toLowerCase();

      return _store.update<Result<User>>((state) {
        final users = state['users'] as Map<String, dynamic>;
        final accounts = state['accounts'] as Map<String, dynamic>;
        final transactionsByAccount =
            state['transactionsByAccount'] as Map<String, dynamic>;

        if (normalizedEmail != null) {
          final duplicateEmail = users.values.any((entry) {
            final userMap = entry as Map<String, dynamic>;
            return userMap['normalizedEmail'] == normalizedEmail ||
                (userMap['normalizedEmail'] == null &&
                    userMap['normalizedUsername'] == normalizedEmail);
          });
          if (duplicateEmail) {
            return (
              nextState: null,
              result: const Failure<User>(
                ConflictFailure(resource: 'user', code: 'duplicate_email'),
              ),
            );
          }
        }

        if (normalizedUsername != null) {
          final duplicateUsername = users.values.any((entry) {
            final userMap = entry as Map<String, dynamic>;
            return userMap['normalizedUsername'] == normalizedUsername;
          });
          if (duplicateUsername) {
            return (
              nextState: null,
              result: const Failure<User>(
                ConflictFailure(resource: 'user', code: 'duplicate_username'),
              ),
            );
          }
        }

        final userId = _nextUniqueMapKey('usr', users);
        final accountId = _nextUniqueAccountId(accounts);

        // NOTE: Unsalted SHA-256 via HashHelper is for local simulation only.
        final passwordHash = HashHelper.hashPassword(password);

        users[userId] = <String, dynamic>{
          'id': userId,
          'email': ?trimmedEmail,
          'normalizedEmail': ?normalizedEmail,
          'username': ?trimmedUsername,
          'normalizedUsername': ?normalizedUsername,
          'passwordHash': passwordHash,
        };

        final initialBalance = _store.config.initialUserBalance;
        accounts[accountId] = <String, dynamic>{
          'id': accountId,
          'accountNumber': accountId,
          'ownerUserId': userId,
          'balanceMinorUnits': initialBalance.minorUnits,
          'currencyCode': initialBalance.currencyCode,
          'fractionalDigits': initialBalance.fractionalDigits,
          'status': BankAccountStatus.active.name,
        };
        transactionsByAccount[accountId] = <dynamic>[];
        state['activeSessionUserId'] = userId;

        return (
          nextState: state,
          result: Success<User>(
            User(id: userId, email: trimmedEmail, username: trimmedUsername),
          ),
        );
      });
    });
  }

  /// Authenticates an existing user by case-insensitive trimmed [email] or
  /// legacy [username] and [password], activating their session.
  Future<Result<User>> login({
    String? email,
    String? username,
    required String password,
  }) {
    return _guard<User>('login', () async {
      final validationFailure = _validateAuthCredentials(
        email: email,
        username: username,
        password: password,
      );
      if (validationFailure != null) {
        return Failure<User>(validationFailure);
      }

      final normalizedEmail = email != null
          ? Validators.normalizeEmail(email)
          : null;
      final normalizedUsername = username?.trim().toLowerCase();
      final enteredHash = HashHelper.hashPassword(password);

      return _store.update<Result<User>>((state) {
        final users = state['users'] as Map<String, dynamic>;
        Map<String, dynamic>? matchedUser;

        for (final entry in users.values) {
          final userMap = entry as Map<String, dynamic>;
          if (normalizedEmail != null) {
            if (userMap['normalizedEmail'] == normalizedEmail ||
                (userMap['normalizedEmail'] == null &&
                    userMap['normalizedUsername'] == normalizedEmail)) {
              matchedUser = userMap;
              break;
            }
          } else if (normalizedUsername != null &&
              userMap['normalizedUsername'] == normalizedUsername) {
            matchedUser = userMap;
            break;
          }
        }

        if (matchedUser == null || matchedUser['passwordHash'] != enteredHash) {
          return (
            nextState: null,
            result: const Failure<User>(
              UnauthenticatedFailure(code: 'invalid_credentials'),
            ),
          );
        }

        final user = _decodeUser(matchedUser);
        state['activeSessionUserId'] = user.id;

        return (nextState: state, result: Success<User>(user));
      });
    });
  }

  /// Clears the active session while keeping registered users and accounts
  /// persisted.
  Future<Result<void>> logout() {
    return _guard<void>('logout', () async {
      return _store.update<Result<void>>((state) {
        if (state['activeSessionUserId'] == null) {
          return (nextState: null, result: Result.voidSuccess);
        }
        state['activeSessionUserId'] = null;
        return (nextState: state, result: Result.voidSuccess);
      });
    });
  }

  /// Returns all [BankAccount] records owned by the active authenticated user,
  /// or an empty list when the user owns no accounts.
  Future<Result<List<BankAccount>>> getAccounts() {
    return _guard<List<BankAccount>>('get_accounts', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Failure<List<BankAccount>>(
          UnauthenticatedFailure(code: 'session_required'),
        );
      }

      final accounts = state['accounts'] as Map<String, dynamic>;
      final owned = <BankAccount>[];
      for (final entry in accounts.values) {
        final accountMap = entry as Map<String, dynamic>;
        if (accountMap['ownerUserId'] == sessionUserId) {
          owned.add(_decodeAccount(accountMap));
        }
      }
      return Success<List<BankAccount>>(List<BankAccount>.unmodifiable(owned));
    });
  }

  /// Returns the [BankAccount] matching [accountId] owned by the active
  /// authenticated user, or [NotFoundFailure] if absent or owned by another
  /// user.
  Future<Result<BankAccount>> getAccountById({required String accountId}) {
    return _guard<BankAccount>('get_account_by_id', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Failure<BankAccount>(
          UnauthenticatedFailure(code: 'session_required'),
        );
      }

      final trimmedAccountId = accountId.trim();
      if (trimmedAccountId.isEmpty) {
        return const Failure<BankAccount>(
          ValidationFailure(field: 'accountId', code: 'empty'),
        );
      }

      final accounts = state['accounts'] as Map<String, dynamic>;
      final accountMap = accounts[trimmedAccountId] as Map<String, dynamic>?;
      if (accountMap == null || accountMap['ownerUserId'] != sessionUserId) {
        return Failure<BankAccount>(
          NotFoundFailure(resource: 'account', identifier: trimmedAccountId),
        );
      }

      return Success<BankAccount>(_decodeAccount(accountMap));
    });
  }

  /// Idempotently provisions a zero-balance primary [BankAccount] for the
  /// active authenticated user, returning the existing primary account if one
  /// already exists.
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) {
    return _guard<BankAccount>('provision_primary_account', () async {
      final normalizedCurrency = currencyCode.trim().toUpperCase();
      final currencyMetadata = CurrencyMetadata.lookup(normalizedCurrency);
      if (currencyMetadata == null) {
        return const Failure<BankAccount>(
          ValidationFailure(field: 'currencyCode', code: 'invalid'),
        );
      }
      if (currencyMetadata.currencyCode != _store.config.currencyCode ||
          currencyMetadata.fractionalDigits != _store.config.fractionalDigits) {
        return const Failure<BankAccount>(
          ValidationFailure(field: 'currencyCode', code: 'currency_mismatch'),
        );
      }

      return _store.update<Result<BankAccount>>((state) {
        final sessionUserId = _resolveAuthenticatedUserId(state);
        if (sessionUserId == null) {
          return (
            nextState: null,
            result: const Failure<BankAccount>(
              UnauthenticatedFailure(code: 'session_required'),
            ),
          );
        }

        final existing = _findAccountByOwner(state, sessionUserId);
        if (existing != null) {
          return (
            nextState: null,
            result: Success<BankAccount>(_decodeAccount(existing)),
          );
        }

        final accounts = state['accounts'] as Map<String, dynamic>;
        final transactionsByAccount =
            state['transactionsByAccount'] as Map<String, dynamic>;
        final accountId = _nextUniqueAccountId(accounts);
        final zeroBalance = Money.zero(
          currencyCode: currencyMetadata.currencyCode,
          fractionalDigits: currencyMetadata.fractionalDigits,
        );

        final newRecord = <String, dynamic>{
          'id': accountId,
          'accountNumber': accountId,
          'ownerUserId': sessionUserId,
          'balanceMinorUnits': zeroBalance.minorUnits,
          'currencyCode': zeroBalance.currencyCode,
          'fractionalDigits': zeroBalance.fractionalDigits,
          'status': BankAccountStatus.active.name,
        };
        accounts[accountId] = newRecord;
        transactionsByAccount[accountId] = <dynamic>[];

        return (
          nextState: state,
          result: Success<BankAccount>(_decodeAccount(newRecord)),
        );
      });
    });
  }

  /// Returns the [BankAccount] owned by the active authenticated user.
  Future<Result<BankAccount?>> getCurrentAccount() {
    return _guard<BankAccount?>('get_current_account', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Failure<BankAccount?>(
          UnauthenticatedFailure(code: 'session_required'),
        );
      }

      final accountMap = _findAccountByOwner(state, sessionUserId);
      if (accountMap == null) {
        return Failure<BankAccount?>(
          NotFoundFailure(resource: 'account', identifier: sessionUserId),
        );
      }

      return Success<BankAccount?>(_decodeAccount(accountMap));
    });
  }

  /// Deposits a strictly positive [amount] into the active user's account and
  /// appends a deposit transaction in the same state snapshot.
  Future<Result<BankAccount>> deposit({
    required Money amount,
    String? idempotencyKey,
  }) {
    return _guard<BankAccount>('deposit', () async {
      return _runIdempotentUpdate<BankAccount>(
        idempotencyKey: idempotencyKey,
        operation: 'deposit',
        fingerprint: _amountFingerprint(amount),
        execute: (state, sessionUserId) {
          if (!amount.isPositive) {
            return (
              nextState: null,
              result: const Failure<BankAccount>(
                ValidationFailure(field: 'amount', code: 'non_positive'),
              ),
            );
          }

          final accountMap = _findAccountByOwner(state, sessionUserId);
          if (accountMap == null) {
            return (
              nextState: null,
              result: Failure<BankAccount>(
                NotFoundFailure(resource: 'account', identifier: sessionUserId),
              ),
            );
          }

          final account = _decodeAccount(accountMap);
          if (!_hasMatchingCurrency(amount, account.balance)) {
            return (
              nextState: null,
              result: const Failure<BankAccount>(
                ValidationFailure(
                  field: 'currencyCode',
                  code: 'currency_mismatch',
                ),
              ),
            );
          }

          final Money updatedBalance;
          try {
            updatedBalance = account.balance.add(amount);
          } on RangeError {
            return (
              nextState: null,
              result: const Failure<BankAccount>(
                ValidationFailure(field: 'amount', code: 'overflow'),
              ),
            );
          }

          final now = _clock().toUtc();
          final txId = _nextTransactionId(state);
          final transaction = BankTransaction(
            id: txId,
            accountId: account.id,
            type: BankTransactionType.deposit,
            amount: amount,
            createdAt: now,
            description: 'Deposit',
          );

          final updatedAccount = account.copyWith(balance: updatedBalance);

          accountMap['balanceMinorUnits'] = updatedBalance.minorUnits;
          _appendTransactionRecord(state, transaction);

          return (
            nextState: state,
            result: Success<BankAccount>(updatedAccount),
          );
        },
      );
    });
  }

  /// Withdraws a strictly positive [amount] from the active user's account when
  /// funds are sufficient, recording the withdrawal in the same snapshot.
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    String? idempotencyKey,
  }) {
    return _guard<BankAccount>('withdraw', () async {
      return _runIdempotentUpdate<BankAccount>(
        idempotencyKey: idempotencyKey,
        operation: 'withdraw',
        fingerprint: _amountFingerprint(amount),
        execute: (state, sessionUserId) {
          if (!amount.isPositive) {
            return (
              nextState: null,
              result: const Failure<BankAccount>(
                ValidationFailure(field: 'amount', code: 'non_positive'),
              ),
            );
          }

          final accountMap = _findAccountByOwner(state, sessionUserId);
          if (accountMap == null) {
            return (
              nextState: null,
              result: Failure<BankAccount>(
                NotFoundFailure(resource: 'account', identifier: sessionUserId),
              ),
            );
          }

          final account = _decodeAccount(accountMap);
          if (!_hasMatchingCurrency(amount, account.balance)) {
            return (
              nextState: null,
              result: const Failure<BankAccount>(
                ValidationFailure(
                  field: 'currencyCode',
                  code: 'currency_mismatch',
                ),
              ),
            );
          }

          if (amount.minorUnits > account.balance.minorUnits) {
            return (
              nextState: null,
              result: Failure<BankAccount>(
                InsufficientFundsFailure(
                  requiredAmount: amount,
                  availableAmount: account.balance,
                ),
              ),
            );
          }

          final updatedBalance = account.balance.subtract(amount);
          final now = _clock().toUtc();
          final txId = _nextTransactionId(state);
          final transaction = BankTransaction(
            id: txId,
            accountId: account.id,
            type: BankTransactionType.withdrawal,
            amount: amount,
            createdAt: now,
            description: 'Withdrawal',
          );

          final updatedAccount = account.copyWith(balance: updatedBalance);

          accountMap['balanceMinorUnits'] = updatedBalance.minorUnits;
          _appendTransactionRecord(state, transaction);

          return (
            nextState: state,
            result: Success<BankAccount>(updatedAccount),
          );
        },
      );
    });
  }

  /// Atomically transfers [amount] from the active user's account to
  /// [recipientAccountId], updating both balances, both transaction ledgers,
  /// and transfer receipts in one state snapshot.
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    String? idempotencyKey,
  }) {
    return _guard<TransferReceipt>('transfer', () async {
      final trimmedRecipientId = recipientAccountId.trim();

      return _runIdempotentUpdate<TransferReceipt>(
        idempotencyKey: idempotencyKey,
        operation: 'transfer',
        fingerprint: '$trimmedRecipientId|${_amountFingerprint(amount)}',
        execute: (state, sessionUserId) {
          if (trimmedRecipientId.isEmpty) {
            return (
              nextState: null,
              result: const Failure<TransferReceipt>(
                ValidationFailure(field: 'recipientAccountId', code: 'empty'),
              ),
            );
          }

          if (!amount.isPositive) {
            return (
              nextState: null,
              result: const Failure<TransferReceipt>(
                ValidationFailure(field: 'amount', code: 'non_positive'),
              ),
            );
          }

          final senderMap = _findAccountByOwner(state, sessionUserId);
          if (senderMap == null) {
            return (
              nextState: null,
              result: Failure<TransferReceipt>(
                NotFoundFailure(resource: 'account', identifier: sessionUserId),
              ),
            );
          }

          final sender = _decodeAccount(senderMap);
          if (trimmedRecipientId == sender.id) {
            return (
              nextState: null,
              result: const Failure<TransferReceipt>(
                ConflictFailure(resource: 'transfer', code: 'self_transfer'),
              ),
            );
          }

          final accounts = state['accounts'] as Map<String, dynamic>;
          final recipientMap =
              accounts[trimmedRecipientId] as Map<String, dynamic>?;
          if (recipientMap == null) {
            return (
              nextState: null,
              result: Failure<TransferReceipt>(
                NotFoundFailure(
                  resource: 'recipient_account',
                  identifier: trimmedRecipientId,
                ),
              ),
            );
          }

          final recipient = _decodeAccount(recipientMap);
          if (!_hasMatchingCurrency(amount, sender.balance) ||
              !_hasMatchingCurrency(amount, recipient.balance)) {
            return (
              nextState: null,
              result: const Failure<TransferReceipt>(
                ValidationFailure(
                  field: 'currencyCode',
                  code: 'currency_mismatch',
                ),
              ),
            );
          }

          if (amount.minorUnits > sender.balance.minorUnits) {
            return (
              nextState: null,
              result: Failure<TransferReceipt>(
                InsufficientFundsFailure(
                  requiredAmount: amount,
                  availableAmount: sender.balance,
                ),
              ),
            );
          }

          final Money newRecipientBalance;
          try {
            newRecipientBalance = recipient.balance.add(amount);
          } on RangeError {
            return (
              nextState: null,
              result: const Failure<TransferReceipt>(
                ValidationFailure(field: 'amount', code: 'overflow'),
              ),
            );
          }

          final newSenderBalance = sender.balance.subtract(amount);
          final now = _clock().toUtc();

          final receipts = state['transferReceipts'] as Map<String, dynamic>;
          final transferId = _nextUniqueMapKey('trf', receipts);
          final senderTxId = _nextTransactionId(state);
          final recipientTxId = _nextTransactionId(
            state,
            excluding: <String>{senderTxId},
          );

          final debitTx = BankTransaction(
            id: senderTxId,
            accountId: sender.id,
            type: BankTransactionType.transferDebit,
            amount: amount,
            createdAt: now,
            description: 'Transfer to ${recipient.id}',
          );

          final creditTx = BankTransaction(
            id: recipientTxId,
            accountId: recipient.id,
            type: BankTransactionType.transferCredit,
            amount: amount,
            createdAt: now,
            description: 'Transfer from ${sender.id}',
          );

          final receipt = TransferReceipt(
            transferId: transferId,
            senderAccountId: sender.id,
            recipientAccountId: recipient.id,
            recipientAccountNumber: recipient.accountNumber,
            senderTransactionId: senderTxId,
            recipientTransactionId: recipientTxId,
            amount: amount,
            createdAt: now,
          );

          senderMap['balanceMinorUnits'] = newSenderBalance.minorUnits;
          recipientMap['balanceMinorUnits'] = newRecipientBalance.minorUnits;
          _appendTransactionRecord(state, debitTx);
          _appendTransactionRecord(state, creditTx);
          receipts[transferId] = <String, dynamic>{
            'transferId': receipt.transferId,
            'senderAccountId': receipt.senderAccountId,
            'recipientAccountId': receipt.recipientAccountId,
            'recipientAccountNumber': receipt.recipientAccountNumber,
            'senderTransactionId': receipt.senderTransactionId,
            'recipientTransactionId': receipt.recipientTransactionId,
            'amountMinorUnits': receipt.amount.minorUnits,
            'currencyCode': receipt.amount.currencyCode,
            'fractionalDigits': receipt.amount.fractionalDigits,
            'createdAtIso': receipt.createdAt.toIso8601String(),
          };

          return (nextState: state, result: Success<TransferReceipt>(receipt));
        },
      );
    });
  }

  /// Returns newest-first [BankTransaction] entities for [accountId] after
  /// verifying that the active user owns the requested account.
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) {
    return _guard<List<BankTransaction>>('get_transactions', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Failure<List<BankTransaction>>(
          UnauthenticatedFailure(code: 'session_required'),
        );
      }

      final trimmedAccountId = accountId.trim();
      if (trimmedAccountId.isEmpty) {
        return const Failure<List<BankTransaction>>(
          ValidationFailure(field: 'accountId', code: 'empty'),
        );
      }

      final accounts = state['accounts'] as Map<String, dynamic>;
      final accountMap = accounts[trimmedAccountId] as Map<String, dynamic>?;
      if (accountMap == null) {
        return Failure<List<BankTransaction>>(
          NotFoundFailure(resource: 'account', identifier: trimmedAccountId),
        );
      }

      if (accountMap['ownerUserId'] != sessionUserId) {
        return const Failure<List<BankTransaction>>(
          UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );
      }

      final transactionsByAccount =
          state['transactionsByAccount'] as Map<String, dynamic>;
      final rawList =
          transactionsByAccount[trimmedAccountId] as List<dynamic>? ??
          const <dynamic>[];

      final decoded =
          rawList
              .map((item) => _decodeTransaction(item as Map<String, dynamic>))
              .toList(growable: true)
            ..sort(_compareTransactionsNewestFirst);

      return Success<List<BankTransaction>>(
        List<BankTransaction>.unmodifiable(decoded),
      );
    });
  }

  /// Returns a deterministically ordered page of [BankTransaction] records for
  /// [accountId] owned by the active user (`createdAt` descending, then `id`
  /// descending).
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) {
    return _guard<TransactionPage>('get_transactions_page', () async {
      final state = await _store.readState();
      final sessionUserId = _resolveAuthenticatedUserId(state);
      if (sessionUserId == null) {
        return const Failure<TransactionPage>(
          UnauthenticatedFailure(code: 'session_required'),
        );
      }

      if (limit < TransactionRepository.minPageLimit ||
          limit > TransactionRepository.maxPageLimit) {
        return const Failure<TransactionPage>(
          ValidationFailure(field: 'limit', code: 'out_of_range'),
        );
      }

      final trimmedAccountId = accountId.trim();
      if (trimmedAccountId.isEmpty) {
        return const Failure<TransactionPage>(
          ValidationFailure(field: 'accountId', code: 'empty'),
        );
      }

      final accounts = state['accounts'] as Map<String, dynamic>;
      final accountMap = accounts[trimmedAccountId] as Map<String, dynamic>?;
      if (accountMap == null) {
        return Failure<TransactionPage>(
          NotFoundFailure(resource: 'account', identifier: trimmedAccountId),
        );
      }

      if (accountMap['ownerUserId'] != sessionUserId) {
        return const Failure<TransactionPage>(
          UnauthorizedFailure(resource: 'transactions', action: 'read'),
        );
      }

      final transactionsByAccount =
          state['transactionsByAccount'] as Map<String, dynamic>;
      final rawList =
          transactionsByAccount[trimmedAccountId] as List<dynamic>? ??
          const <dynamic>[];

      final decoded =
          rawList
              .map((item) => _decodeTransaction(item as Map<String, dynamic>))
              .toList(growable: true)
            ..sort(_compareTransactionsNewestFirst);

      final filtered = cursor == null
          ? decoded
          : decoded
                .where((tx) {
                  final txUtc = tx.createdAt.toUtc();
                  final cursorUtc = cursor.createdAt.toUtc();
                  if (txUtc.isBefore(cursorUtc)) {
                    return true;
                  }
                  if (txUtc.isAtSameMomentAs(cursorUtc)) {
                    return tx.id.compareTo(cursor.id) < 0;
                  }
                  return false;
                })
                .toList(growable: false);

      final hasMore = filtered.length > limit;
      final pageItems = hasMore ? filtered.sublist(0, limit) : filtered;
      final nextCursor = hasMore
          ? TransactionCursor(
              createdAt: pageItems.last.createdAt,
              id: pageItems.last.id,
            )
          : null;

      return Success<TransactionPage>(
        TransactionPage(
          items: pageItems,
          nextCursor: nextCursor,
          hasMore: hasMore,
        ),
      );
    });
  }

  static int _compareTransactionsNewestFirst(
    BankTransaction a,
    BankTransaction b,
  ) {
    final dateComparison = b.createdAt.toUtc().compareTo(a.createdAt.toUtc());
    if (dateComparison != 0) {
      return dateComparison;
    }
    return b.id.compareTo(a.id);
  }

  /// Resolves the active session user ID only if it exists and references an
  /// actual registered user in `state['users']`.
  String? _resolveAuthenticatedUserId(Map<String, dynamic> state) {
    final sessionUserId = state['activeSessionUserId'] as String?;
    if (sessionUserId == null) {
      return null;
    }

    final users = state['users'] as Map<String, dynamic>;
    if (!users.containsKey(sessionUserId)) {
      return null;
    }

    return sessionUserId;
  }

  Future<Result<T>> _guard<T>(
    String operation,
    Future<Result<T>> Function() action,
  ) async {
    try {
      return await action();
    } on MockBankStorageException catch (error) {
      return Failure<T>(StorageFailure(operation: operation, cause: error));
    } on HiveError catch (error) {
      return Failure<T>(StorageFailure(operation: operation, cause: error));
    } catch (error, stackTrace) {
      return Failure<T>(
        UnexpectedFailure(cause: error, stackTrace: stackTrace),
      );
    }
  }

  String _amountFingerprint(Money amount) =>
      '${amount.minorUnits}|${amount.currencyCode}|${amount.fractionalDigits}';

  Future<Result<T>> _runIdempotentUpdate<T>({
    required String? idempotencyKey,
    required String operation,
    required String fingerprint,
    required ({Map<String, dynamic>? nextState, Result<T> result}) Function(
      Map<String, dynamic> state,
      String sessionUserId,
    )
    execute,
  }) {
    String? pendingCacheKey;
    _IdempotencyRecord? pendingRecord;

    return _store.update<Result<T>>(
      (state) {
        final sessionUserId = _resolveAuthenticatedUserId(state);
        if (sessionUserId == null) {
          return (
            nextState: null,
            result: Failure<T>(
              const UnauthenticatedFailure(code: 'session_required'),
            ),
          );
        }

        return _executeIdempotent<T>(
          idempotencyKey: idempotencyKey,
          sessionUserId: sessionUserId,
          operation: operation,
          fingerprint: fingerprint,
          onStageCommit: (cacheKey, record) {
            pendingCacheKey = cacheKey;
            pendingRecord = record;
          },
          execute: () => execute(state, sessionUserId),
        );
      },
      onCommitted: (result) {
        if (pendingCacheKey != null &&
            pendingRecord != null &&
            result.isSuccess) {
          _idempotencyCache[pendingCacheKey!] = pendingRecord!;
        }
      },
    );
  }

  ({Map<String, dynamic>? nextState, Result<T> result}) _executeIdempotent<T>({
    required String? idempotencyKey,
    required String sessionUserId,
    required String operation,
    required String fingerprint,
    required void Function(String cacheKey, _IdempotencyRecord record)
    onStageCommit,
    required ({Map<String, dynamic>? nextState, Result<T> result}) Function()
    execute,
  }) {
    final trimmedKey = idempotencyKey?.trim();
    if (idempotencyKey != null && (trimmedKey == null || trimmedKey.isEmpty)) {
      return (
        nextState: null,
        result: Failure<T>(
          const ValidationFailure(field: 'idempotencyKey', code: 'empty'),
        ),
      );
    }

    if (trimmedKey != null) {
      final cacheKey = '$sessionUserId:$trimmedKey';
      final existing = _idempotencyCache[cacheKey];
      if (existing != null) {
        if (existing.operation == operation &&
            existing.fingerprint == fingerprint) {
          return (nextState: null, result: existing.result as Result<T>);
        }
        return (
          nextState: null,
          result: Failure<T>(
            const ConflictFailure(
              resource: 'idempotency_key',
              code: 'idempotency_key_reused',
            ),
          ),
        );
      }

      final outcome = execute();
      if (outcome.result.isSuccess) {
        onStageCommit(
          cacheKey,
          _IdempotencyRecord(
            operation: operation,
            fingerprint: fingerprint,
            result: outcome.result,
          ),
        );
      }
      return outcome;
    }

    return execute();
  }

  ValidationFailure? _validateAuthCredentials({
    String? email,
    String? username,
    required String password,
  }) {
    if (email != null) {
      final emailError = Validators.validateEmail(email);
      if (emailError != null) {
        final code = email.trim().isEmpty ? 'empty' : 'invalid';
        return ValidationFailure(field: 'email', code: code);
      }
    }

    if (username != null || email == null) {
      final candidate = username ?? '';
      final usernameError = Validators.validateUsername(candidate);
      if (usernameError != null) {
        final trimmed = candidate.trim();
        final String code;
        if (trimmed.isEmpty) {
          code = 'empty';
        } else if (trimmed.length < 3) {
          code = 'too_short';
        } else {
          code = 'invalid';
        }
        return ValidationFailure(field: 'username', code: code);
      }
    }

    final passwordError = Validators.validatePassword(password);
    if (passwordError != null) {
      final String code;
      if (password.isEmpty) {
        code = 'empty';
      } else if (password.length < 6) {
        code = 'too_short';
      } else {
        code = 'invalid';
      }
      return ValidationFailure(field: 'password', code: code);
    }

    return null;
  }

  String _nextUniqueAccountId(Map<String, dynamic> existingAccounts) {
    for (var attempt = 0; attempt < _maxIdGenerationAttempts; attempt++) {
      final candidate = _accountIdGenerator().trim();
      if (candidate.isNotEmpty && !existingAccounts.containsKey(candidate)) {
        return candidate;
      }
    }
    throw StateError('Failed to generate a unique account ID.');
  }

  String _nextUniqueMapKey(String prefix, Map<String, dynamic> existing) {
    for (var attempt = 0; attempt < _maxIdGenerationAttempts; attempt++) {
      final candidate = _nextEntityId(prefix).trim();
      if (candidate.isNotEmpty && !existing.containsKey(candidate)) {
        return candidate;
      }
    }
    throw StateError('Failed to generate a unique $prefix identifier.');
  }

  String _nextTransactionId(
    Map<String, dynamic> state, {
    Set<String> excluding = const {},
  }) {
    final transactionsByAccount =
        state['transactionsByAccount'] as Map<String, dynamic>;
    final existingIds = <String>{...excluding};
    for (final rawList in transactionsByAccount.values) {
      final accountRecords = rawList as List<dynamic>;
      for (final raw in accountRecords) {
        final map = raw as Map<String, dynamic>;
        existingIds.add(map['id'] as String);
      }
    }

    for (var attempt = 0; attempt < _maxIdGenerationAttempts; attempt++) {
      final candidate = _nextEntityId('tx').trim();
      if (candidate.isNotEmpty && !existingIds.contains(candidate)) {
        return candidate;
      }
    }
    throw StateError('Failed to generate a unique transaction identifier.');
  }

  Map<String, dynamic>? _findAccountByOwner(
    Map<String, dynamic> state,
    String ownerUserId,
  ) {
    final accounts = state['accounts'] as Map<String, dynamic>;
    for (final entry in accounts.values) {
      final accountMap = entry as Map<String, dynamic>;
      if (accountMap['ownerUserId'] == ownerUserId) {
        return accountMap;
      }
    }
    return null;
  }

  bool _hasMatchingCurrency(Money a, Money b) {
    return a.currencyCode == b.currencyCode &&
        a.fractionalDigits == b.fractionalDigits;
  }

  void _appendTransactionRecord(
    Map<String, dynamic> state,
    BankTransaction transaction,
  ) {
    final transactionsByAccount =
        state['transactionsByAccount'] as Map<String, dynamic>;
    final list =
        (transactionsByAccount[transaction.accountId] as List<dynamic>?) ??
        <dynamic>[];
    list.add(<String, dynamic>{
      'id': transaction.id,
      'accountId': transaction.accountId,
      'type': transaction.type.name,
      'amountMinorUnits': transaction.amount.minorUnits,
      'currencyCode': transaction.amount.currencyCode,
      'fractionalDigits': transaction.amount.fractionalDigits,
      'createdAtIso': transaction.createdAt.toIso8601String(),
      'description': transaction.description,
    });
    transactionsByAccount[transaction.accountId] = list;
  }

  User _decodeUser(Map<String, dynamic> map) {
    return User(
      id: map['id'] as String,
      email: map['email'] as String?,
      username: map['username'] as String?,
    );
  }

  BankAccount _decodeAccount(Map<String, dynamic> map) {
    final id = map['id'] as String;
    final accountNumber = (map['accountNumber'] as String?) ?? id;
    final rawStatus = map['status'] as String?;
    final status = rawStatus != null
        ? BankAccountStatus.values.byName(rawStatus)
        : BankAccountStatus.active;
    return BankAccount(
      id: id,
      ownerUserId: map['ownerUserId'] as String,
      accountNumber: accountNumber,
      balance: Money.fromMinorUnits(
        map['balanceMinorUnits'] as int,
        currencyCode: map['currencyCode'] as String,
        fractionalDigits: map['fractionalDigits'] as int?,
      ),
      status: status,
    );
  }

  BankTransaction _decodeTransaction(Map<String, dynamic> map) {
    return BankTransaction(
      id: map['id'] as String,
      accountId: map['accountId'] as String,
      type: BankTransactionType.values.byName(map['type'] as String),
      amount: Money.fromMinorUnits(
        map['amountMinorUnits'] as int,
        currencyCode: map['currencyCode'] as String,
        fractionalDigits: map['fractionalDigits'] as int?,
      ),
      createdAt: DateTime.parse(map['createdAtIso'] as String),
      description: map['description'] as String?,
    );
  }

  static final Random _cardRandom = Random.secure();
  static const int _maxCustomCardsPerUser = 5;
  int _cardSequence = 0;

  Map<String, dynamic> _getOrCreateVirtualCardsMap(Map<String, dynamic> state) {
    final existing = state['virtualCards'];
    if (existing is Map<String, dynamic>) {
      return existing;
    }
    final created = <String, dynamic>{};
    state['virtualCards'] = created;
    return created;
  }

  String _nextUniqueVirtualCardId(Map<String, dynamic> virtualCards) {
    for (var attempt = 0; attempt < _maxIdGenerationAttempts; attempt++) {
      _cardSequence += 1;
      final candidate = 'vc-${_clock().microsecondsSinceEpoch}-$_cardSequence';
      if (!virtualCards.containsKey(candidate)) {
        return candidate;
      }
    }
    throw StateError('Unable to generate unique mock virtual card id.');
  }

  /// Returns all [VirtualCard] records owned by the currently authenticated
  /// user, ordered deterministically by `createdAt ASC, id ASC`.
  ///
  /// Automatically ensures a single pre-created default virtual card exists
  /// when the user has a bank account (including legacy v1 snapshots).
  Future<Result<List<VirtualCard>>> getCards() {
    return _guard<List<VirtualCard>>('get_cards', () async {
      return _store.update<Result<List<VirtualCard>>>((state) {
        final sessionUserId = _resolveAuthenticatedUserId(state);
        if (sessionUserId == null) {
          return (
            nextState: null,
            result: const Failure<List<VirtualCard>>(
              UnauthenticatedFailure(code: 'session_required'),
            ),
          );
        }

        final primaryAccount = _findAccountByOwner(state, sessionUserId);
        var mutated = false;
        Map<String, dynamic> virtualCards =
            state['virtualCards'] as Map<String, dynamic>? ??
            const <String, dynamic>{};
        if (primaryAccount != null) {
          virtualCards = _getOrCreateVirtualCardsMap(state);
          mutated = _ensureDefaultVirtualCardInState(
            virtualCards: virtualCards,
            ownerUserId: sessionUserId,
            accountId: primaryAccount['id'] as String,
            nowUtc: _clock().toUtc(),
          );
        }

        final ownedCards =
            virtualCards.values
                .map((entry) => entry as Map<String, dynamic>)
                .where((card) => card['ownerUserId'] == sessionUserId)
                .map(_decodeVirtualCard)
                .toList(growable: true)
              ..sort((a, b) {
                final timeCmp = a.createdAt.compareTo(b.createdAt);
                if (timeCmp != 0) return timeCmp;
                return a.id.compareTo(b.id);
              });

        return (
          nextState: mutated ? state : null,
          result: Success<List<VirtualCard>>(
            List<VirtualCard>.unmodifiable(ownedCards),
          ),
        );
      });
    });
  }

  /// Creates a custom [VirtualCard] linked to an owned active bank account,
  /// enforcing the 5 non-closed custom card limit and idempotent replay rules.
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) {
    return _guard<VirtualCard>('create_virtual_card', () async {
      final trimmedAccountId = accountId.trim();
      if (trimmedAccountId.isEmpty) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'accountId', code: 'invalid'),
        );
      }

      final normalizedName = VirtualCard.normalizeCardholderName(
        cardholderName,
      );
      if (!VirtualCard.isValidCardholderName(normalizedName)) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'cardholderName', code: 'invalid'),
        );
      }

      final trimmedKey = idempotencyKey.trim();
      if (trimmedKey.isEmpty) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
        );
      }

      String? committedCacheKey;
      final fingerprint = '$trimmedAccountId|$normalizedName';

      return _store.update<Result<VirtualCard>>(
        (state) {
          final sessionUserId = _resolveAuthenticatedUserId(state);
          if (sessionUserId == null) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                UnauthenticatedFailure(code: 'session_required'),
              ),
            );
          }

          final cacheKey = '$sessionUserId:create_virtual_card:$trimmedKey';
          final cached = _idempotencyCache[cacheKey];
          if (cached != null) {
            if (cached.fingerprint != fingerprint) {
              return (
                nextState: null,
                result: const Failure<VirtualCard>(
                  ConflictFailure(
                    resource: 'create_virtual_card',
                    code: 'idempotency_key_reused',
                  ),
                ),
              );
            }
            return (
              nextState: null,
              result: cached.result as Result<VirtualCard>,
            );
          }

          final accounts = state['accounts'] as Map<String, dynamic>;
          final accountRecord =
              accounts[trimmedAccountId] as Map<String, dynamic>?;
          if (accountRecord == null ||
              accountRecord['ownerUserId'] != sessionUserId) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                NotFoundFailure(resource: 'account'),
              ),
            );
          }

          final accountStatus =
              (accountRecord['status'] as String?) ?? 'active';
          if (accountStatus != BankAccountStatus.active.name) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                ConflictFailure(
                  resource: 'account',
                  code: 'account_not_active',
                ),
              ),
            );
          }

          final virtualCards = _getOrCreateVirtualCardsMap(state);
          final nonClosedCustomCount = virtualCards.values
              .map((entry) => entry as Map<String, dynamic>)
              .where(
                (card) =>
                    card['ownerUserId'] == sessionUserId &&
                    card['cardKind'] == 'custom' &&
                    (card['status'] == 'active' || card['status'] == 'frozen'),
              )
              .length;
          if (nonClosedCustomCount >= _maxCustomCardsPerUser) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                ConflictFailure(
                  resource: 'virtual_card',
                  code: 'custom_card_limit_reached',
                ),
              ),
            );
          }

          final nowUtc = _clock().toUtc();
          final cardId = _nextUniqueVirtualCardId(virtualCards);
          final displayNumber = _nextUniqueCardDisplayNumber(virtualCards);
          final last4 = displayNumber.substring(displayNumber.length - 4);
          final expiryYear = nowUtc.year + 4;
          final expiryMonth = nowUtc.month;

          final cardRecord = <String, dynamic>{
            'id': cardId,
            'ownerUserId': sessionUserId,
            'accountId': trimmedAccountId,
            'cardKind': 'custom',
            'cardholderName': normalizedName,
            'displayNumber': displayNumber,
            'last4': last4,
            'expiryMonth': expiryMonth,
            'expiryYear': expiryYear,
            'status': VirtualCardStatus.active.name,
            'createdAtIso': nowUtc.toIso8601String(),
            'updatedAtIso': nowUtc.toIso8601String(),
          };
          virtualCards[cardId] = cardRecord;
          committedCacheKey = cacheKey;

          return (
            nextState: state,
            result: Success<VirtualCard>(_decodeVirtualCard(cardRecord)),
          );
        },
        onCommitted: (result) {
          if (committedCacheKey != null && result is Success<VirtualCard>) {
            _idempotencyCache[committedCacheKey!] = _IdempotencyRecord(
              operation: 'create_virtual_card',
              fingerprint: fingerprint,
              result: result,
            );
          }
        },
      );
    });
  }

  /// Updates an owned virtual card's status between `active` and `frozen`,
  /// rejecting `closed` requests, closed cards, and mismatched idempotency keys.
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) {
    return _guard<VirtualCard>('set_virtual_card_status', () async {
      final trimmedCardId = cardId.trim();
      if (trimmedCardId.isEmpty) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'cardId', code: 'invalid'),
        );
      }

      if (status != VirtualCardStatus.active &&
          status != VirtualCardStatus.frozen) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'cardStatus', code: 'invalid'),
        );
      }

      final trimmedKey = idempotencyKey.trim();
      if (trimmedKey.isEmpty) {
        return const Failure<VirtualCard>(
          ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
        );
      }

      String? committedCacheKey;
      final fingerprint = '$trimmedCardId|${status.name}';

      return _store.update<Result<VirtualCard>>(
        (state) {
          final sessionUserId = _resolveAuthenticatedUserId(state);
          if (sessionUserId == null) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                UnauthenticatedFailure(code: 'session_required'),
              ),
            );
          }

          final cacheKey = '$sessionUserId:set_virtual_card_status:$trimmedKey';
          final cached = _idempotencyCache[cacheKey];
          if (cached != null) {
            if (cached.fingerprint != fingerprint) {
              return (
                nextState: null,
                result: const Failure<VirtualCard>(
                  ConflictFailure(
                    resource: 'set_virtual_card_status',
                    code: 'idempotency_key_reused',
                  ),
                ),
              );
            }
            return (
              nextState: null,
              result: cached.result as Result<VirtualCard>,
            );
          }

          final virtualCards =
              state['virtualCards'] as Map<String, dynamic>? ??
              const <String, dynamic>{};
          final accounts = state['accounts'] as Map<String, dynamic>;
          final cardRecord =
              virtualCards[trimmedCardId] as Map<String, dynamic>?;
          final linkedAccountId = cardRecord?['accountId'] as String?;
          final linkedAccount = linkedAccountId != null
              ? accounts[linkedAccountId] as Map<String, dynamic>?
              : null;

          if (cardRecord == null ||
              cardRecord['ownerUserId'] != sessionUserId ||
              linkedAccount == null ||
              linkedAccount['ownerUserId'] != sessionUserId) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                NotFoundFailure(resource: 'virtual_card'),
              ),
            );
          }

          final currentStatus = cardRecord['status'] as String;
          if (currentStatus == VirtualCardStatus.closed.name) {
            return (
              nextState: null,
              result: const Failure<VirtualCard>(
                ConflictFailure(
                  resource: 'virtual_card',
                  code: 'virtual_card_closed',
                ),
              ),
            );
          }

          var mutated = false;
          if (currentStatus != status.name) {
            cardRecord['status'] = status.name;
            cardRecord['updatedAtIso'] = _clock().toUtc().toIso8601String();
            mutated = true;
          }
          committedCacheKey = cacheKey;

          return (
            nextState: mutated ? state : null,
            result: Success<VirtualCard>(_decodeVirtualCard(cardRecord)),
          );
        },
        onCommitted: (result) {
          if (committedCacheKey != null && result is Success<VirtualCard>) {
            _idempotencyCache[committedCacheKey!] = _IdempotencyRecord(
              operation: 'set_virtual_card_status',
              fingerprint: fingerprint,
              result: result,
            );
          }
        },
      );
    });
  }

  bool _ensureDefaultVirtualCardInState({
    required Map<String, dynamic> virtualCards,
    required String ownerUserId,
    required String accountId,
    required DateTime nowUtc,
  }) {
    final alreadyExists = virtualCards.values.any((entry) {
      final map = entry as Map<String, dynamic>;
      return map['ownerUserId'] == ownerUserId && map['cardKind'] == 'default';
    });
    if (alreadyExists) {
      return false;
    }

    final cardId = _nextUniqueVirtualCardId(virtualCards);
    final displayNumber = _nextUniqueCardDisplayNumber(virtualCards);
    final last4 = displayNumber.substring(displayNumber.length - 4);
    virtualCards[cardId] = <String, dynamic>{
      'id': cardId,
      'ownerUserId': ownerUserId,
      'accountId': accountId,
      'cardKind': 'default',
      'cardholderName': null,
      'displayNumber': displayNumber,
      'last4': last4,
      'expiryMonth': nowUtc.month,
      'expiryYear': nowUtc.year + 4,
      'status': VirtualCardStatus.active.name,
      'createdAtIso': nowUtc.toIso8601String(),
      'updatedAtIso': nowUtc.toIso8601String(),
    };
    return true;
  }

  String _nextUniqueCardDisplayNumber(Map<String, dynamic> virtualCards) {
    final used = virtualCards.values
        .map((entry) => (entry as Map<String, dynamic>)['displayNumber'])
        .whereType<String>()
        .toSet();
    for (var attempt = 0; attempt < _maxIdGenerationAttempts; attempt++) {
      final partA = _cardRandom.nextInt(10000).toString().padLeft(4, '0');
      final partB = _cardRandom.nextInt(10000).toString().padLeft(4, '0');
      final candidate = 'NV-DEMO-$partA-$partB';
      if (!used.contains(candidate)) {
        return candidate;
      }
    }
    throw StateError('Unable to generate unique mock virtual card number.');
  }

  VirtualCard _decodeVirtualCard(Map<String, dynamic> map) {
    final rawKind = map['cardKind'] as String;
    final kind = rawKind == 'default'
        ? VirtualCardKind.defaultCard
        : VirtualCardKind.custom;
    final createdAt = DateTime.parse(map['createdAtIso'] as String).toUtc();
    final updatedAtIso = map['updatedAtIso'] as String?;
    final updatedAt = updatedAtIso != null
        ? DateTime.parse(updatedAtIso).toUtc()
        : createdAt;
    return VirtualCard(
      id: map['id'] as String,
      ownerUserId: map['ownerUserId'] as String,
      accountId: map['accountId'] as String,
      kind: kind,
      cardholderName: map['cardholderName'] as String?,
      displayNumber: map['displayNumber'] as String,
      last4: map['last4'] as String,
      expiryMonth: map['expiryMonth'] as int,
      expiryYear: map['expiryYear'] as int,
      status: VirtualCardStatus.values.byName(map['status'] as String),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }
}
