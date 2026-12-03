import 'dart:async';

import 'package:hive/hive.dart';

import '../../core/domain/currency_metadata.dart';
import '../../core/domain/entities/bank_transaction.dart';
import '../../core/domain/entities/virtual_card.dart';
import '../../core/domain/money.dart';
import 'mock_bank_config.dart';

final class _StoreOperationContext {
  bool isActive = true;
}

/// Exception thrown by [MockBankStore] when persisted state is missing,
/// malformed, has an unsupported schema version, or fails underlying I/O.
final class MockBankStorageException implements Exception {
  /// Machine-readable storage error code.
  final String code;

  /// Optional underlying cause object for diagnostics.
  final Object? cause;

  const MockBankStorageException(this.code, {this.cause});

  @override
  String toString() => 'MockBankStorageException(code: $code, cause: $cause)';
}

/// Hive-backed persistence store for the simulated mock banking backend.
///
/// Ownership & concurrency contract:
/// - **Single-owner requirement:** Exactly one [MockBankStore] instance must
///   own a given Hive [Box] at runtime; creating multiple instances over the
///   same box bypasses the per-instance FIFO queue.
/// - Persists the entire mock state as one record under Hive key [stateKey]
///   (`'state'`) using Hive primitives, `Map`s, and `List`s.
/// - Every write prepares an isolated snapshot and writes it with one
///   `box.put('state', snapshot)` call, and every read/write passes through an
///   internal FIFO async queue so readers wait for pending writes and concurrent
///   writes cannot interleave or lose updates.
/// - Re-entrant store calls (`initialize`, `readState`, or `update` invoked from
///   inside an active operation) return a [Future] failing with a [StateError]
///   via a per-invocation [Zone] context whose active flag is cleared in
///   `finally` when the outer operation completes or fails, avoiding deadlocks
///   and false positives on deferred post-completion callbacks.
/// - Architectural limitation: [Zone]-based detection cannot intercept calls
///   deliberately run outside the inherited [Zone] (for example `Zone.root.run`
///   or an external-zone callback awaited inside a mutator) or calls made
///   through a second [MockBankStore] instance over the same Hive [Box].
/// - Because Hive is an embedded key-value store (not an ACID relational
///   database), it does NOT provide multi-process locking, WAL/fsync crash
///   durability guarantees, or storage encryption here. Single-record snapshot
///   rewrites also scale linearly with total record count and are intended only
///   for local mock backend simulation.
class MockBankStore {
  /// Hive key holding the serialized mock backend snapshot.
  static const String stateKey = 'state';

  /// Current schema version persisted inside the state record.
  static const int currentSchemaVersion = 1;

  static const List<String> _requiredMapSections = <String>[
    'users',
    'accounts',
    'transactionsByAccount',
    'transferReceipts',
  ];

  static final RegExp _currencyCodePattern = RegExp(r'^[A-Z]{3}$');
  static final Set<String> _validTransactionTypes = BankTransactionType.values
      .map((type) => type.name)
      .toSet();

  final Box<Map> _box;

  /// Configuration governing currency and demo recipient seeding.
  final MockBankConfig config;

  final Object _reentrancyToken = Object();
  Future<void> _queueTail = Future<void>.value();

  /// Creates a [MockBankStore] backed by an injected [box] and [config].
  MockBankStore({required Box<Map> box, required this.config}) : _box = box;

  /// Idempotently initializes the persisted state and ensures the configured
  /// demo recipient account exists without overwriting existing users or
  /// account balances.
  ///
  /// Throws [MockBankStorageException] if existing persisted state is
  /// malformed or uses an unsupported schema version, preserving the existing
  /// stored record untouched.
  Future<void> initialize() {
    return _enqueue<void>(() async {
      final existing = _readRawStateUnlocked();
      if (existing == null) {
        final initialState = _buildInitialState();
        await _writeSnapshotUnlocked(initialState);
        return;
      }

      final normalized = _validateAndNormalizeStateUnlocked(existing);
      final accounts = normalized['accounts'] as Map<String, dynamic>;
      for (final entry in accounts.entries) {
        final accountRecord = entry.value as Map<String, dynamic>;
        final accountCurrency = _validateCurrencyFields(
          accountRecord,
          'invalid_account_currency',
          entry.key,
        );
        if (accountCurrency.currencyCode != config.currencyCode ||
            accountCurrency.fractionalDigits != config.fractionalDigits) {
          throw MockBankStorageException(
            'config_currency_mismatch',
            cause:
                '${entry.key}:${accountCurrency.currencyCode}/'
                '${accountCurrency.fractionalDigits} vs '
                '${config.currencyCode}/${config.fractionalDigits}',
          );
        }
      }

      final transactionsByAccount =
          normalized['transactionsByAccount'] as Map<String, dynamic>;

      var changed = false;
      if (!accounts.containsKey(config.demoRecipientAccountId)) {
        accounts[config.demoRecipientAccountId] = _buildDemoRecipientAccount();
        changed = true;
      }
      if (!transactionsByAccount.containsKey(config.demoRecipientAccountId)) {
        transactionsByAccount[config.demoRecipientAccountId] = <dynamic>[];
        changed = true;
      }

      if (changed) {
        await _writeSnapshotUnlocked(normalized);
      }
    });
  }

  /// Waits for all previously queued writes to finish and returns a safe deep
  /// copy of the persisted state without performing any write side-effect.
  ///
  /// Throws [MockBankStorageException] if the store has not been initialized
  /// or if persisted state is corrupted/incompatible.
  Future<Map<String, dynamic>> readState() {
    return _enqueue<Map<String, dynamic>>(() async {
      final raw = _readRawStateUnlocked();
      if (raw == null) {
        throw const MockBankStorageException('not_initialized');
      }
      return _validateAndNormalizeStateUnlocked(raw);
    });
  }

  /// Executes [mutator] exclusively after all prior queued operations finish.
  ///
  /// [mutator] receives an isolated working copy of the current state and
  /// returns a record containing an optional `nextState` and a `result`. If
  /// [mutator] throws before returning, or returns `nextState == null`, the
  /// previously persisted state in Hive remains completely unchanged.
  ///
  /// Throws [MockBankStorageException] if the store has not been initialized,
  /// if persisted state is malformed, or if persistence fails.
  Future<T> update<T>(
    FutureOr<({Map<String, dynamic>? nextState, T result})> Function(
      Map<String, dynamic> workingCopy,
    )
    mutator, {
    void Function(T result)? onCommitted,
  }) {
    return _enqueue<T>(() async {
      final raw = _readRawStateUnlocked();
      if (raw == null) {
        throw const MockBankStorageException('not_initialized');
      }
      final workingCopy = _validateAndNormalizeStateUnlocked(raw);
      final outcome = await mutator(workingCopy);

      if (outcome.nextState != null) {
        final validatedSnapshot = _validateAndNormalizeStateUnlocked(
          outcome.nextState!,
        );
        await _writeSnapshotUnlocked(validatedSnapshot);
      }

      onCommitted?.call(outcome.result);

      return outcome.result;
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final activeContext = Zone.current[_reentrancyToken];
    if (activeContext is _StoreOperationContext && activeContext.isActive) {
      return Future<T>.error(
        StateError(
          'Re-entrant MockBankStore operation detected. Do not call '
          'initialize, readState, or update from inside an active '
          'MockBankStore operation.',
        ),
      );
    }

    final previous = _queueTail;
    final gate = Completer<void>();
    _queueTail = gate.future;

    return previous.then((_) async {
      final context = _StoreOperationContext();
      try {
        return await runZoned(
          action,
          zoneValues: <Object?, Object?>{_reentrancyToken: context},
        );
      } finally {
        context.isActive = false;
        if (!gate.isCompleted) {
          gate.complete();
        }
      }
    });
  }

  Map<dynamic, dynamic>? _readRawStateUnlocked() {
    try {
      return _box.get(stateKey);
    } catch (error) {
      throw MockBankStorageException('read_failed', cause: error);
    }
  }

  Future<void> _writeSnapshotUnlocked(Map<String, dynamic> state) async {
    try {
      await _box.put(stateKey, _deepCopyMap(state));
    } on MockBankStorageException {
      rethrow;
    } catch (error) {
      throw MockBankStorageException('write_failed', cause: error);
    }
  }

  Map<String, dynamic> _validateAndNormalizeStateUnlocked(
    Map<dynamic, dynamic> raw,
  ) {
    final normalized = _deepCopyMap(raw);

    final schemaVersion = normalized['schemaVersion'];
    if (schemaVersion is! int || schemaVersion != currentSchemaVersion) {
      throw MockBankStorageException(
        'unsupported_schema_version',
        cause: schemaVersion,
      );
    }

    final activeSessionUserId = normalized['activeSessionUserId'];
    if (activeSessionUserId != null && activeSessionUserId is! String) {
      throw MockBankStorageException(
        'invalid_active_session_user_id',
        cause: activeSessionUserId,
      );
    }

    for (final sectionKey in _requiredMapSections) {
      final section = normalized[sectionKey];
      if (section is! Map<String, dynamic>) {
        throw MockBankStorageException('missing_or_invalid_$sectionKey');
      }
    }

    final users = normalized['users'] as Map<String, dynamic>;
    for (final entry in users.entries) {
      if (entry.key.trim().isEmpty) {
        throw MockBankStorageException('invalid_user_id', cause: entry.key);
      }
      final record = entry.value;
      if (record is! Map<String, dynamic>) {
        throw MockBankStorageException(
          'corrupted_users_entry',
          cause: entry.key,
        );
      }
      _validateUserRecord(entry.key, record);
    }

    final accounts = normalized['accounts'] as Map<String, dynamic>;
    final accountCurrencies = <String, CurrencyMetadata>{};
    for (final entry in accounts.entries) {
      if (entry.key.trim().isEmpty) {
        throw MockBankStorageException('invalid_account_id', cause: entry.key);
      }
      final record = entry.value;
      if (record is! Map<String, dynamic>) {
        throw MockBankStorageException(
          'corrupted_accounts_entry',
          cause: entry.key,
        );
      }
      accountCurrencies[entry.key] = _validateAccountRecord(
        entry.key,
        record,
        users,
      );
    }

    final transactionsByAccount =
        normalized['transactionsByAccount'] as Map<String, dynamic>;
    final seenTransactionIds = <String>{};
    final transactionsByAccountAndId =
        <String, Map<String, Map<String, dynamic>>>{};
    final transferLegsById = <String, String>{};

    for (final entry in transactionsByAccount.entries) {
      if (entry.key.trim().isEmpty) {
        throw MockBankStorageException(
          'invalid_transactions_account_id',
          cause: entry.key,
        );
      }
      if (!accounts.containsKey(entry.key)) {
        throw MockBankStorageException(
          'orphan_transactions_account',
          cause: entry.key,
        );
      }
      final list = entry.value;
      if (list is! List<dynamic>) {
        throw MockBankStorageException(
          'invalid_transactions_list',
          cause: entry.key,
        );
      }
      final accountCurrency = accountCurrencies[entry.key]!;
      final accountTransactionsById = <String, Map<String, dynamic>>{};
      transactionsByAccountAndId[entry.key] = accountTransactionsById;

      for (var index = 0; index < list.length; index++) {
        final item = list[index];
        if (item is! Map<String, dynamic>) {
          throw MockBankStorageException(
            'corrupted_transaction_entry',
            cause: entry.key,
          );
        }
        final validatedTx = _validateTransactionRecord(
          entry.key,
          index,
          item,
          accountCurrency,
        );
        if (!seenTransactionIds.add(validatedTx.id)) {
          throw MockBankStorageException(
            'duplicate_transaction_id',
            cause: validatedTx.id,
          );
        }
        accountTransactionsById[validatedTx.id] = item;
        if (validatedTx.type == BankTransactionType.transferDebit.name ||
            validatedTx.type == BankTransactionType.transferCredit.name) {
          transferLegsById[validatedTx.id] = validatedTx.type;
        }
      }
    }

    final transferReceipts =
        normalized['transferReceipts'] as Map<String, dynamic>;
    final referencedReceiptTransactionIds = <String>{};
    for (final entry in transferReceipts.entries) {
      if (entry.key.trim().isEmpty) {
        throw MockBankStorageException(
          'invalid_transfer_receipt_id',
          cause: entry.key,
        );
      }
      final record = entry.value;
      if (record is! Map<String, dynamic>) {
        throw MockBankStorageException(
          'corrupted_transferReceipts_entry',
          cause: entry.key,
        );
      }
      _validateTransferReceiptRecord(
        entry.key,
        record,
        accounts: accounts,
        accountCurrencies: accountCurrencies,
        transactionsByAccountAndId: transactionsByAccountAndId,
        referencedReceiptTransactionIds: referencedReceiptTransactionIds,
      );
    }

    for (final legEntry in transferLegsById.entries) {
      if (!referencedReceiptTransactionIds.contains(legEntry.key)) {
        throw MockBankStorageException(
          'orphan_transfer_transaction',
          cause: legEntry.key,
        );
      }
    }

    // Backward-compatible optional virtualCards section: existing v1 snapshots
    // lacking this key remain untouched without altering snapshot shape.
    if (normalized.containsKey('virtualCards')) {
      final virtualCards = normalized['virtualCards'];
      if (virtualCards is! Map<String, dynamic>) {
        throw const MockBankStorageException('missing_or_invalid_virtualCards');
      }
      final seenDisplayNumbers = <String>{};
      final defaultOwners = <String>{};
      for (final entry in virtualCards.entries) {
        if (entry.key.trim().isEmpty) {
          throw MockBankStorageException(
            'invalid_virtual_card_id',
            cause: entry.key,
          );
        }
        final record = entry.value;
        if (record is! Map<String, dynamic>) {
          throw MockBankStorageException(
            'corrupted_virtualCards_entry',
            cause: entry.key,
          );
        }
        _validateVirtualCardRecord(
          entry.key,
          record,
          users: users,
          accounts: accounts,
          seenDisplayNumbers: seenDisplayNumbers,
          defaultOwners: defaultOwners,
        );
      }
    }

    return normalized;
  }

  static void _validateVirtualCardRecord(
    String cardKey,
    Map<String, dynamic> record, {
    required Map<String, dynamic> users,
    required Map<String, dynamic> accounts,
    required Set<String> seenDisplayNumbers,
    required Set<String> defaultOwners,
  }) {
    if (record.containsKey('cvv') ||
        record.containsKey('cvc') ||
        record.containsKey('securityCode')) {
      throw MockBankStorageException(
        'forbidden_virtual_card_cvv',
        cause: cardKey,
      );
    }

    final id = _requireNonEmptyString(
      record,
      'id',
      'invalid_virtual_card_record',
      cardKey,
    );
    if (id != cardKey) {
      throw MockBankStorageException(
        'invalid_virtual_card_record',
        cause: '$cardKey.id',
      );
    }

    final ownerUserId = _requireNonEmptyString(
      record,
      'ownerUserId',
      'invalid_virtual_card_record',
      cardKey,
    );
    if (!users.containsKey(ownerUserId)) {
      throw MockBankStorageException(
        'orphan_virtual_card_owner',
        cause: '$cardKey.ownerUserId',
      );
    }

    final accountId = _requireNonEmptyString(
      record,
      'accountId',
      'invalid_virtual_card_record',
      cardKey,
    );
    final accountRecord = accounts[accountId] as Map<String, dynamic>?;
    if (accountRecord == null || accountRecord['ownerUserId'] != ownerUserId) {
      throw MockBankStorageException(
        'orphan_virtual_card_account',
        cause: '$cardKey.accountId',
      );
    }

    final rawKind = _requireNonEmptyString(
      record,
      'cardKind',
      'invalid_virtual_card_record',
      cardKey,
    );
    final VirtualCardKind kind;
    switch (rawKind) {
      case 'default':
        kind = VirtualCardKind.defaultCard;
      case 'custom':
        kind = VirtualCardKind.custom;
      default:
        throw MockBankStorageException(
          'invalid_virtual_card_record',
          cause: '$cardKey.cardKind',
        );
    }

    final rawName = record['cardholderName'];
    if (rawName != null && rawName is! String) {
      throw MockBankStorageException(
        'invalid_virtual_card_record',
        cause: '$cardKey.cardholderName',
      );
    }

    final displayNumber = _requireNonEmptyString(
      record,
      'displayNumber',
      'invalid_virtual_card_record',
      cardKey,
    );
    final last4 = _requireNonEmptyString(
      record,
      'last4',
      'invalid_virtual_card_record',
      cardKey,
    );
    final expiryMonth = record['expiryMonth'];
    final expiryYear = record['expiryYear'];
    if (expiryMonth is! int || expiryYear is! int) {
      throw MockBankStorageException(
        'invalid_virtual_card_record',
        cause: '$cardKey.expiry',
      );
    }

    final rawStatus = _requireNonEmptyString(
      record,
      'status',
      'invalid_virtual_card_record',
      cardKey,
    );
    final VirtualCardStatus status;
    switch (rawStatus) {
      case 'active':
        status = VirtualCardStatus.active;
      case 'frozen':
        status = VirtualCardStatus.frozen;
      case 'closed':
        status = VirtualCardStatus.closed;
      default:
        throw MockBankStorageException(
          'invalid_virtual_card_record',
          cause: '$cardKey.status',
        );
    }

    final createdAt = _requireTimestampIso(
      record,
      'invalid_virtual_card_record',
      cardKey,
    );
    final updatedAtIso = record['updatedAtIso'];
    final DateTime updatedAt;
    if (updatedAtIso == null) {
      updatedAt = createdAt;
    } else if (updatedAtIso is String && updatedAtIso.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(updatedAtIso);
      if (parsed == null) {
        throw MockBankStorageException(
          'invalid_virtual_card_record',
          cause: '$cardKey.updatedAtIso',
        );
      }
      updatedAt = parsed;
    } else {
      throw MockBankStorageException(
        'invalid_virtual_card_record',
        cause: '$cardKey.updatedAtIso',
      );
    }

    try {
      VirtualCard(
        id: id,
        ownerUserId: ownerUserId,
        accountId: accountId,
        kind: kind,
        cardholderName: rawName as String?,
        displayNumber: displayNumber,
        last4: last4,
        expiryMonth: expiryMonth,
        expiryYear: expiryYear,
        status: status,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
    } on ArgumentError catch (error) {
      throw MockBankStorageException(
        'invalid_virtual_card_record',
        cause: '$cardKey:$error',
      );
    }

    if (!seenDisplayNumbers.add(displayNumber)) {
      throw MockBankStorageException(
        'duplicate_virtual_card_number',
        cause: cardKey,
      );
    }
    if (kind == VirtualCardKind.defaultCard &&
        !defaultOwners.add(ownerUserId)) {
      throw MockBankStorageException(
        'duplicate_default_virtual_card',
        cause: ownerUserId,
      );
    }
  }

  static void _validateUserRecord(String userKey, Map<String, dynamic> record) {
    final id = _requireNonEmptyString(
      record,
      'id',
      'invalid_user_record',
      userKey,
    );
    if (id != userKey) {
      throw MockBankStorageException(
        'invalid_user_record',
        cause: '$userKey.id',
      );
    }
    final hasEmail = record.containsKey('email') && record['email'] != null;
    final hasNormalizedEmail =
        record.containsKey('normalizedEmail') &&
        record['normalizedEmail'] != null;
    if (hasEmail || hasNormalizedEmail) {
      _requireNonEmptyString(record, 'email', 'invalid_user_record', userKey);
      _requireNonEmptyString(
        record,
        'normalizedEmail',
        'invalid_user_record',
        userKey,
      );
    }

    final hasUsername =
        record.containsKey('username') && record['username'] != null;
    final hasNormalizedUsername =
        record.containsKey('normalizedUsername') &&
        record['normalizedUsername'] != null;
    if (hasUsername || hasNormalizedUsername) {
      _requireNonEmptyString(
        record,
        'username',
        'invalid_user_record',
        userKey,
      );
      _requireNonEmptyString(
        record,
        'normalizedUsername',
        'invalid_user_record',
        userKey,
      );
    }

    if (!hasEmail && !hasUsername) {
      throw MockBankStorageException(
        'invalid_user_record',
        cause: '$userKey.identity',
      );
    }
    _requireNonEmptyString(
      record,
      'passwordHash',
      'invalid_user_record',
      userKey,
    );
  }

  static CurrencyMetadata _validateAccountRecord(
    String accountKey,
    Map<String, dynamic> record,
    Map<String, dynamic> users,
  ) {
    final id = _requireNonEmptyString(
      record,
      'id',
      'invalid_account_record',
      accountKey,
    );
    if (id != accountKey) {
      throw MockBankStorageException(
        'invalid_account_record',
        cause: '$accountKey.id',
      );
    }
    final ownerUserId = _requireNonEmptyString(
      record,
      'ownerUserId',
      'invalid_account_record',
      accountKey,
    );
    if (ownerUserId != MockBankConfig.demoRecipientOwnerId &&
        !users.containsKey(ownerUserId)) {
      throw MockBankStorageException(
        'orphan_account_owner',
        cause: '$accountKey.ownerUserId',
      );
    }

    final balance = record['balanceMinorUnits'];
    if (balance is! int ||
        balance < Money.minSafeMinorUnits ||
        balance > Money.maxSafeMinorUnits) {
      throw MockBankStorageException(
        'invalid_account_balance',
        cause: '$accountKey.balanceMinorUnits',
      );
    }

    return _validateCurrencyFields(
      record,
      'invalid_account_currency',
      accountKey,
    );
  }

  static ({String id, String type}) _validateTransactionRecord(
    String accountKey,
    int index,
    Map<String, dynamic> record,
    CurrencyMetadata expectedAccountCurrency,
  ) {
    final contextKey = '$accountKey[$index]';
    final id = _requireNonEmptyString(
      record,
      'id',
      'invalid_transaction_id',
      contextKey,
    );
    final accountId = _requireNonEmptyString(
      record,
      'accountId',
      'invalid_transaction_account_id',
      contextKey,
    );
    if (accountId != accountKey) {
      throw MockBankStorageException(
        'invalid_transaction_account_id',
        cause: '$contextKey.accountId',
      );
    }

    final type = record['type'];
    if (type is! String || !_validTransactionTypes.contains(type)) {
      throw MockBankStorageException(
        'invalid_transaction_type',
        cause: '$contextKey.type',
      );
    }

    final amount = record['amountMinorUnits'];
    if (amount is! int || amount <= 0 || amount > Money.maxSafeMinorUnits) {
      throw MockBankStorageException(
        'invalid_transaction_amount',
        cause: '$contextKey.amountMinorUnits',
      );
    }

    final txCurrency = _validateCurrencyFields(
      record,
      'invalid_transaction_currency',
      contextKey,
    );
    if (txCurrency != expectedAccountCurrency) {
      throw MockBankStorageException(
        'invalid_transaction_currency',
        cause: '$contextKey.currencyCode',
      );
    }
    _requireTimestampIso(record, 'invalid_transaction_timestamp', contextKey);

    final description = record['description'];
    if (description != null && description is! String) {
      throw MockBankStorageException(
        'invalid_transaction_description',
        cause: '$contextKey.description',
      );
    }

    return (id: id, type: type);
  }

  static void _validateTransferReceiptRecord(
    String receiptKey,
    Map<String, dynamic> record, {
    required Map<String, dynamic> accounts,
    required Map<String, CurrencyMetadata> accountCurrencies,
    required Map<String, Map<String, Map<String, dynamic>>>
    transactionsByAccountAndId,
    required Set<String> referencedReceiptTransactionIds,
  }) {
    final transferId = _requireNonEmptyString(
      record,
      'transferId',
      'invalid_transfer_receipt',
      receiptKey,
    );
    if (transferId != receiptKey) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.transferId',
      );
    }

    final senderAccountId = _requireNonEmptyString(
      record,
      'senderAccountId',
      'invalid_transfer_receipt',
      receiptKey,
    );
    final recipientAccountId = _requireNonEmptyString(
      record,
      'recipientAccountId',
      'invalid_transfer_receipt',
      receiptKey,
    );
    if (recipientAccountId.trim() == senderAccountId.trim()) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.recipientAccountId',
      );
    }

    final senderTransactionId = _requireNonEmptyString(
      record,
      'senderTransactionId',
      'invalid_transfer_receipt',
      receiptKey,
    );
    final recipientTransactionId = _requireNonEmptyString(
      record,
      'recipientTransactionId',
      'invalid_transfer_receipt',
      receiptKey,
    );
    if (senderTransactionId == recipientTransactionId) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.recipientTransactionId',
      );
    }

    final amount = record['amountMinorUnits'];
    if (amount is! int || amount <= 0 || amount > Money.maxSafeMinorUnits) {
      throw MockBankStorageException(
        'invalid_transfer_receipt_amount',
        cause: '$receiptKey.amountMinorUnits',
      );
    }

    final receiptCurrency = _validateCurrencyFields(
      record,
      'invalid_transfer_receipt_currency',
      receiptKey,
    );
    final receiptTimestamp = _requireTimestampIso(
      record,
      'invalid_transfer_receipt_timestamp',
      receiptKey,
    );

    if (!accounts.containsKey(senderAccountId)) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.senderAccountId',
      );
    }
    if (!accounts.containsKey(recipientAccountId)) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.recipientAccountId',
      );
    }

    final senderAccountCurrency = accountCurrencies[senderAccountId]!;
    final recipientAccountCurrency = accountCurrencies[recipientAccountId]!;
    if (receiptCurrency != senderAccountCurrency ||
        receiptCurrency != recipientAccountCurrency) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.currencyCode',
      );
    }

    final senderTx =
        transactionsByAccountAndId[senderAccountId]?[senderTransactionId];
    if (senderTx == null ||
        senderTx['accountId'] != senderAccountId ||
        senderTx['type'] != BankTransactionType.transferDebit.name ||
        senderTx['amountMinorUnits'] != amount) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.senderTransactionId',
      );
    }

    final recipientTx =
        transactionsByAccountAndId[recipientAccountId]?[recipientTransactionId];
    if (recipientTx == null ||
        recipientTx['accountId'] != recipientAccountId ||
        recipientTx['type'] != BankTransactionType.transferCredit.name ||
        recipientTx['amountMinorUnits'] != amount) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.recipientTransactionId',
      );
    }

    final senderTxCurrency = _validateCurrencyFields(
      senderTx,
      'invalid_transfer_receipt',
      '$receiptKey.senderTransactionId',
    );
    final recipientTxCurrency = _validateCurrencyFields(
      recipientTx,
      'invalid_transfer_receipt',
      '$receiptKey.recipientTransactionId',
    );
    if (senderTxCurrency != receiptCurrency ||
        recipientTxCurrency != receiptCurrency) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.currencyCode',
      );
    }

    final senderTxTimestamp = DateTime.parse(
      senderTx['createdAtIso'] as String,
    );
    final recipientTxTimestamp = DateTime.parse(
      recipientTx['createdAtIso'] as String,
    );
    if (!senderTxTimestamp.isAtSameMomentAs(receiptTimestamp) ||
        !recipientTxTimestamp.isAtSameMomentAs(receiptTimestamp)) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.createdAtIso',
      );
    }

    if (!referencedReceiptTransactionIds.add(senderTransactionId)) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.senderTransactionId',
      );
    }
    if (!referencedReceiptTransactionIds.add(recipientTransactionId)) {
      throw MockBankStorageException(
        'invalid_transfer_receipt',
        cause: '$receiptKey.recipientTransactionId',
      );
    }
  }

  static String _requireNonEmptyString(
    Map<String, dynamic> record,
    String field,
    String errorCode,
    String recordKey,
  ) {
    final value = record[field];
    if (value is! String || value.trim().isEmpty) {
      throw MockBankStorageException(errorCode, cause: '$recordKey.$field');
    }
    return value;
  }

  static CurrencyMetadata _validateCurrencyFields(
    Map<String, dynamic> record,
    String errorCode,
    String recordKey,
  ) {
    final currencyCode = record['currencyCode'];
    if (currencyCode is! String ||
        !_currencyCodePattern.hasMatch(currencyCode)) {
      throw MockBankStorageException(
        errorCode,
        cause: '$recordKey.currencyCode',
      );
    }

    final rawFractionalDigits = record['fractionalDigits'];
    if (rawFractionalDigits == null) {
      final registered = CurrencyMetadata.lookup(currencyCode);
      if (registered == null || registered.fractionalDigits != 2) {
        throw MockBankStorageException(
          errorCode,
          cause: '$recordKey.fractionalDigits',
        );
      }
      return registered;
    }

    if (rawFractionalDigits is! int) {
      throw MockBankStorageException(
        errorCode,
        cause: '$recordKey.fractionalDigits',
      );
    }

    try {
      return CurrencyMetadata.resolve(
        currencyCode: currencyCode,
        fractionalDigits: rawFractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw MockBankStorageException(errorCode, cause: error);
    }
  }

  static DateTime _requireTimestampIso(
    Map<String, dynamic> record,
    String errorCode,
    String recordKey,
  ) {
    final createdAtIso = record['createdAtIso'];
    if (createdAtIso is! String || createdAtIso.trim().isEmpty) {
      throw MockBankStorageException(
        errorCode,
        cause: '$recordKey.createdAtIso',
      );
    }
    final parsed = DateTime.tryParse(createdAtIso);
    if (parsed == null) {
      throw MockBankStorageException(
        errorCode,
        cause: '$recordKey.createdAtIso',
      );
    }
    return parsed;
  }

  Map<String, dynamic> _buildInitialState() {
    return <String, dynamic>{
      'schemaVersion': currentSchemaVersion,
      'activeSessionUserId': null,
      'users': <String, dynamic>{},
      'accounts': <String, dynamic>{
        config.demoRecipientAccountId: _buildDemoRecipientAccount(),
      },
      'transactionsByAccount': <String, dynamic>{
        config.demoRecipientAccountId: <dynamic>[],
      },
      'transferReceipts': <String, dynamic>{},
    };
  }

  Map<String, dynamic> _buildDemoRecipientAccount() {
    return <String, dynamic>{
      'id': config.demoRecipientAccountId,
      'accountNumber': config.demoRecipientAccountId,
      'ownerUserId': MockBankConfig.demoRecipientOwnerId,
      'balanceMinorUnits': config.demoRecipientInitialBalance.minorUnits,
      'currencyCode': config.demoRecipientInitialBalance.currencyCode,
      'fractionalDigits': config.demoRecipientInitialBalance.fractionalDigits,
      'status': 'active',
    };
  }

  static Map<String, dynamic> _deepCopyMap(Map<dynamic, dynamic> source) {
    final copy = <String, dynamic>{};
    source.forEach((key, value) {
      if (key is! String) {
        throw MockBankStorageException('invalid_map_key', cause: key);
      }
      copy[key] = _copyValue(value);
    });
    return copy;
  }

  static List<dynamic> _deepCopyList(List<dynamic> source) {
    return List<dynamic>.generate(
      source.length,
      (index) => _copyValue(source[index]),
      growable: true,
    );
  }

  static dynamic _copyValue(dynamic value) {
    if (value is Map) {
      return _deepCopyMap(value);
    }
    if (value is List) {
      return _deepCopyList(value);
    }
    return value;
  }
}
