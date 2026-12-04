import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/domain/currency_metadata.dart';
import '../../../core/domain/entities/admin_deposit_receipt.dart';
import '../../../core/domain/entities/bank_account.dart';
import '../../../core/domain/entities/transfer_receipt.dart';
import '../../../core/domain/money.dart';

/// Strict DTO representing a row returned from `public.bank_accounts` or
/// `public.provision_primary_account`.
final class RemoteBankAccountRecord {
  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');
  static final RegExp _unsignedIntegerPattern = RegExp(r'^\d+$');

  final String id;
  final String ownerUserId;
  final String accountNumber;
  final String currencyCode;
  final int fractionalDigits;
  final int balanceMinorUnits;
  final BankAccountStatus status;
  final bool isPrimary;
  final DateTime createdAt;
  final DateTime updatedAt;

  const RemoteBankAccountRecord({
    required this.id,
    required this.ownerUserId,
    required this.accountNumber,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.balanceMinorUnits,
    required this.status,
    required this.isPrimary,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Strictly parses a Supabase JSON row into a [RemoteBankAccountRecord].
  ///
  /// Throws a [FormatException] on missing fields, unsupported statuses,
  /// non-integer/out-of-range monetary values, or malformed metadata.
  factory RemoteBankAccountRecord.fromJson(Map<String, dynamic> json) {
    final id = _requireNonEmptyString(json, 'id');
    final ownerUserId = _requireNonEmptyString(json, 'owner_user_id');
    final accountNumber = _requireNonEmptyString(json, 'account_number');

    final rawCurrency = _requireNonEmptyString(json, 'currency_code');
    final currencyCode = rawCurrency.trim().toUpperCase();
    if (!_currencyPattern.hasMatch(currencyCode)) {
      throw const FormatException('Invalid currency_code in account record.');
    }

    final fractionalDigits = _parseFractionalDigits(json['fractional_digits']);
    final balanceMinorUnits = _parseBalanceMinorUnits(
      json['balance_minor_units'],
    );
    final status = _parseStatus(json['status']);
    final isPrimary = _requireBool(json, 'is_primary');
    final createdAt = _parseTimestamp(json, 'created_at');
    final updatedAt = _parseTimestamp(json, 'updated_at');

    // Validate currency metadata and Money bounds eagerly at the boundary.
    try {
      Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid account monetary metadata: $error');
    }

    return RemoteBankAccountRecord(
      id: id,
      ownerUserId: ownerUserId,
      accountNumber: accountNumber,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
      balanceMinorUnits: balanceMinorUnits,
      status: status,
      isPrimary: isPrimary,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Converts this validated record into a domain [BankAccount].
  BankAccount toDomain() {
    return BankAccount(
      id: id,
      ownerUserId: ownerUserId,
      accountNumber: accountNumber,
      balance: Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      status: status,
    );
  }

  static String _requireNonEmptyString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing or invalid string field "$key".');
    }
    return value.trim();
  }

  static bool _requireBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! bool) {
      throw FormatException('Missing or invalid boolean field "$key".');
    }
    return value;
  }

  static int _parseFractionalDigits(Object? value) {
    if (value is! int) {
      throw const FormatException('fractional_digits must be an integer.');
    }
    if (value < CurrencyMetadata.minFractionalDigits ||
        value > CurrencyMetadata.maxFractionalDigits) {
      throw const FormatException('fractional_digits must be between 0 and 4.');
    }
    return value;
  }

  static int _parseBalanceMinorUnits(Object? value) {
    final BigInt parsed;
    if (value is int) {
      parsed = BigInt.from(value);
    } else if (value is String) {
      final trimmed = value.trim();
      if (!_unsignedIntegerPattern.hasMatch(trimmed)) {
        throw const FormatException(
          'balance_minor_units string must be an exact non-negative integer.',
        );
      }
      parsed = BigInt.parse(trimmed);
    } else {
      throw const FormatException(
        'balance_minor_units must be an integer or exact integer string.',
      );
    }

    if (parsed < BigInt.zero || parsed > BigInt.from(Money.maxSafeMinorUnits)) {
      throw const FormatException(
        'balance_minor_units must be between 0 and 9007199254740991.',
      );
    }

    return parsed.toInt();
  }

  static BankAccountStatus _parseStatus(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid status field.');
    }
    return switch (value.trim()) {
      'active' => BankAccountStatus.active,
      'frozen' => BankAccountStatus.frozen,
      'closed' => BankAccountStatus.closed,
      _ => throw FormatException('Unsupported bank account status: "$value".'),
    };
  }

  static DateTime _parseTimestamp(Map<String, dynamic> json, String key) {
    final raw = _requireNonEmptyString(json, key);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw FormatException('Invalid ISO-8601 timestamp for "$key".');
    }
    return parsed.toUtc();
  }
}

/// Thin remote datasource wrapping the injected [supabase.SupabaseClient] for
/// `public.bank_accounts` reads and `public.provision_primary_account` RPC.
///
/// Never performs direct `INSERT`, `UPDATE`, or `DELETE` writes on
/// `public.bank_accounts`, never accesses Mock storage, and delegates session
/// refresh/deduplication to GoTrue's `auth.getSession()`.
class SupabaseAccountDataSource {
  /// Exact column projection selected from `public.bank_accounts`.
  static const String accountColumns =
      'id, owner_user_id, account_number, currency_code, fractional_digits, '
      'balance_minor_units, status, is_primary, created_at, updated_at';

  final supabase.SupabaseClient _client;

  const SupabaseAccountDataSource({required supabase.SupabaseClient client})
    : _client = client;

  /// Fetches all accounts visible to the authenticated user under RLS, ordered
  /// deterministically by `is_primary DESC, created_at ASC, id ASC`.
  Future<List<RemoteBankAccountRecord>> getAccounts() async {
    await _requireActiveSession();

    final response = await _client
        .from('bank_accounts')
        .select(accountColumns)
        .order('is_primary', ascending: false)
        .order('created_at', ascending: true)
        .order('id', ascending: true);

    return response
        .map<RemoteBankAccountRecord>(
          (row) =>
              RemoteBankAccountRecord.fromJson(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  /// Fetches a single account by internal UUID [accountId], returning `null`
  /// when absent or filtered by RLS.
  Future<RemoteBankAccountRecord?> getAccountById({
    required String accountId,
  }) async {
    await _requireActiveSession();

    final trimmedId = accountId.trim();
    if (trimmedId.isEmpty) {
      throw const FormatException('accountId cannot be empty.');
    }

    final response = await _client
        .from('bank_accounts')
        .select(accountColumns)
        .eq('id', trimmedId)
        .maybeSingle();

    if (response == null) {
      return null;
    }

    return RemoteBankAccountRecord.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  /// Invokes `public.provision_primary_account` via PostgREST RPC and parses
  /// the returned account row strictly.
  Future<RemoteBankAccountRecord> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    await _requireActiveSession();

    final normalizedCurrency = currencyCode.trim().toUpperCase();
    final dynamic response = await _client.rpc(
      'provision_primary_account',
      params: <String, dynamic>{'p_currency_code': normalizedCurrency},
    );

    if (response is! Map) {
      throw const FormatException(
        'Expected a single account object from provision_primary_account RPC.',
      );
    }

    return RemoteBankAccountRecord.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  /// Invokes `public.is_current_user_admin()` to check trusted server-derived
  /// Admin capability for the active authenticated user.
  Future<bool> isCurrentUserAdmin() async {
    await _requireActiveSession();

    final dynamic response = await _client.rpc('is_current_user_admin');
    if (response is! bool) {
      throw const FormatException(
        'Expected a boolean response from is_current_user_admin RPC.',
      );
    }
    return response;
  }

  /// Invokes `public.admin_deposit` via PostgREST RPC and strictly parses the
  /// minimal confirmation payload without fabricating account/owner IDs.
  Future<RemoteAdminDepositReceiptRecord> adminDeposit({
    required String targetAccountNumber,
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? description,
  }) async {
    await _requireActiveSession();

    final trimmedDescription = description?.trim();
    final params = <String, dynamic>{
      'p_target_account_number': targetAccountNumber.trim().toUpperCase(),
      'p_amount_minor_units': amountMinorUnits,
      'p_currency_code': currencyCode.trim().toUpperCase(),
      'p_idempotency_key': idempotencyKey.trim(),
      if (trimmedDescription != null && trimmedDescription.isNotEmpty)
        'p_description': trimmedDescription,
    };

    final dynamic response = await _client.rpc('admin_deposit', params: params);
    if (response is! Map) {
      throw const FormatException(
        'Expected a JSON object from admin_deposit RPC.',
      );
    }

    return RemoteAdminDepositReceiptRecord.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  /// Invokes `public.withdraw_funds` via PostgREST RPC and strictly parses the
  /// returned withdrawal confirmation payload.
  Future<RemoteWithdrawalResultRecord> withdrawFunds({
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? accountId,
    String? description,
  }) async {
    await _requireActiveSession();

    final trimmedAccountId = accountId?.trim();
    final trimmedDescription = description?.trim();
    final params = <String, dynamic>{
      'p_amount_minor_units': amountMinorUnits,
      'p_currency_code': currencyCode.trim().toUpperCase(),
      'p_idempotency_key': idempotencyKey.trim(),
      if (trimmedAccountId != null && trimmedAccountId.isNotEmpty)
        'p_account_id': trimmedAccountId,
      if (trimmedDescription != null && trimmedDescription.isNotEmpty)
        'p_description': trimmedDescription,
    };

    final dynamic response = await _client.rpc(
      'withdraw_funds',
      params: params,
    );
    if (response is! Map) {
      throw const FormatException(
        'Expected a JSON object from withdraw_funds RPC.',
      );
    }

    return RemoteWithdrawalResultRecord.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  /// Invokes `public.transfer_funds` via PostgREST RPC and strictly parses the
  /// returned transfer confirmation payload (without fabricating any recipient
  /// internal UUID).
  Future<RemoteTransferReceiptRecord> transferFunds({
    required String recipientAccountNumber,
    required int amountMinorUnits,
    required String currencyCode,
    required String idempotencyKey,
    String? senderAccountId,
    String? description,
  }) async {
    await _requireActiveSession();

    final trimmedSenderAccountId = senderAccountId?.trim();
    final trimmedDescription = description?.trim();
    final params = <String, dynamic>{
      'p_recipient_account_number': recipientAccountNumber.trim().toUpperCase(),
      'p_amount_minor_units': amountMinorUnits,
      'p_currency_code': currencyCode.trim().toUpperCase(),
      'p_idempotency_key': idempotencyKey.trim(),
      if (trimmedSenderAccountId != null && trimmedSenderAccountId.isNotEmpty)
        'p_sender_account_id': trimmedSenderAccountId,
      if (trimmedDescription != null && trimmedDescription.isNotEmpty)
        'p_description': trimmedDescription,
    };

    final dynamic response = await _client.rpc(
      'transfer_funds',
      params: params,
    );
    if (response is! Map) {
      throw const FormatException(
        'Expected a JSON object from transfer_funds RPC.',
      );
    }

    return RemoteTransferReceiptRecord.fromJson(
      Map<String, dynamic>.from(response),
    );
  }

  Future<void> _requireActiveSession() async {
    final session = await _client.auth.getSession();
    if (session == null ||
        session.isExpired ||
        session.user.id.trim().isEmpty) {
      throw supabase.AuthSessionMissingException();
    }
  }
}

/// Strict DTO for the confirmation JSON returned by `public.admin_deposit`.
final class RemoteAdminDepositReceiptRecord {
  final String transactionId;
  final String accountNumber;
  final int amountMinorUnits;
  final int balanceMinorUnits;
  final String currencyCode;
  final int fractionalDigits;
  final String performedByUserId;
  final DateTime createdAt;

  const RemoteAdminDepositReceiptRecord({
    required this.transactionId,
    required this.accountNumber,
    required this.amountMinorUnits,
    required this.balanceMinorUnits,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.performedByUserId,
    required this.createdAt,
  });

  factory RemoteAdminDepositReceiptRecord.fromJson(Map<String, dynamic> json) {
    final transactionId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'transaction_id',
    );
    final accountNumber = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'account_number',
    );
    final rawCurrency = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'currency_code',
    );
    final currencyCode = rawCurrency.trim().toUpperCase();
    if (!RemoteBankAccountRecord._currencyPattern.hasMatch(currencyCode)) {
      throw const FormatException(
        'Invalid currency_code in admin_deposit response.',
      );
    }
    final fractionalDigits = RemoteBankAccountRecord._parseFractionalDigits(
      json['fractional_digits'],
    );
    final amountMinorUnits = RemoteBankAccountRecord._parseBalanceMinorUnits(
      json['amount_minor_units'],
    );
    if (amountMinorUnits <= 0) {
      throw const FormatException(
        'amount_minor_units in admin_deposit response must be positive.',
      );
    }
    final balanceMinorUnits = RemoteBankAccountRecord._parseBalanceMinorUnits(
      json['balance_minor_units'],
    );
    final performedByUserId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'performed_by_user_id',
    );
    final createdAt = RemoteBankAccountRecord._parseTimestamp(
      json,
      'created_at',
    );

    try {
      Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
      Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid admin_deposit monetary metadata: $error');
    }

    return RemoteAdminDepositReceiptRecord(
      transactionId: transactionId,
      accountNumber: accountNumber,
      amountMinorUnits: amountMinorUnits,
      balanceMinorUnits: balanceMinorUnits,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
      performedByUserId: performedByUserId,
      createdAt: createdAt,
    );
  }

  AdminDepositReceipt toDomain() {
    return AdminDepositReceipt(
      transactionId: transactionId,
      accountNumber: accountNumber,
      amount: Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      balance: Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      performedByUserId: performedByUserId,
      createdAt: createdAt,
    );
  }
}

/// Strict DTO for the confirmation JSON returned by `public.withdraw_funds`.
final class RemoteWithdrawalResultRecord {
  final String transactionId;
  final String accountId;
  final String accountNumber;
  final int amountMinorUnits;
  final int balanceMinorUnits;
  final String currencyCode;
  final int fractionalDigits;
  final String performedByUserId;
  final DateTime createdAt;

  const RemoteWithdrawalResultRecord({
    required this.transactionId,
    required this.accountId,
    required this.accountNumber,
    required this.amountMinorUnits,
    required this.balanceMinorUnits,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.performedByUserId,
    required this.createdAt,
  });

  factory RemoteWithdrawalResultRecord.fromJson(Map<String, dynamic> json) {
    final transactionId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'transaction_id',
    );
    final accountId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'account_id',
    );
    final accountNumber = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'account_number',
    );
    final rawCurrency = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'currency_code',
    );
    final currencyCode = rawCurrency.trim().toUpperCase();
    if (!RemoteBankAccountRecord._currencyPattern.hasMatch(currencyCode)) {
      throw const FormatException(
        'Invalid currency_code in withdraw_funds response.',
      );
    }
    final fractionalDigits = RemoteBankAccountRecord._parseFractionalDigits(
      json['fractional_digits'],
    );
    final amountMinorUnits = RemoteBankAccountRecord._parseBalanceMinorUnits(
      json['amount_minor_units'],
    );
    if (amountMinorUnits <= 0) {
      throw const FormatException(
        'amount_minor_units in withdraw_funds response must be positive.',
      );
    }
    final balanceMinorUnits = RemoteBankAccountRecord._parseBalanceMinorUnits(
      json['balance_minor_units'],
    );
    final performedByUserId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'performed_by_user_id',
    );
    final createdAt = RemoteBankAccountRecord._parseTimestamp(
      json,
      'created_at',
    );

    try {
      Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
      Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid withdraw_funds monetary metadata: $error');
    }

    return RemoteWithdrawalResultRecord(
      transactionId: transactionId,
      accountId: accountId,
      accountNumber: accountNumber,
      amountMinorUnits: amountMinorUnits,
      balanceMinorUnits: balanceMinorUnits,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
      performedByUserId: performedByUserId,
      createdAt: createdAt,
    );
  }

  /// Maps the confirmed withdrawal response to the updated active [BankAccount].
  ///
  /// The `withdraw_funds` RPC guarantees `owner_user_id = performed_by_user_id`
  /// and `status = 'active'` for every successful withdrawal.
  BankAccount toAccountDomain() {
    return BankAccount(
      id: accountId,
      ownerUserId: performedByUserId,
      accountNumber: accountNumber,
      balance: Money.fromMinorUnits(
        balanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      status: BankAccountStatus.active,
    );
  }
}

/// Strict DTO for the confirmation JSON returned by `public.transfer_funds`.
///
/// Preserves the privacy invariant that `recipient_account_id` is omitted by
/// PostgreSQL and maps to `null` in [TransferReceipt.recipientAccountId].
final class RemoteTransferReceiptRecord {
  final String transferId;
  final String senderAccountId;
  final String senderAccountNumber;
  final String recipientAccountNumber;
  final String senderTransactionId;
  final String recipientTransactionId;
  final int amountMinorUnits;
  final int senderBalanceMinorUnits;
  final String currencyCode;
  final int fractionalDigits;
  final String performedByUserId;
  final DateTime createdAt;

  const RemoteTransferReceiptRecord({
    required this.transferId,
    required this.senderAccountId,
    required this.senderAccountNumber,
    required this.recipientAccountNumber,
    required this.senderTransactionId,
    required this.recipientTransactionId,
    required this.amountMinorUnits,
    required this.senderBalanceMinorUnits,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.performedByUserId,
    required this.createdAt,
  });

  factory RemoteTransferReceiptRecord.fromJson(Map<String, dynamic> json) {
    final transferId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'transfer_id',
    );
    final senderAccountId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'sender_account_id',
    );
    final senderAccountNumber = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'sender_account_number',
    );
    final recipientAccountNumber =
        RemoteBankAccountRecord._requireNonEmptyString(
          json,
          'recipient_account_number',
        );
    final senderTransactionId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'sender_transaction_id',
    );
    final recipientTransactionId =
        RemoteBankAccountRecord._requireNonEmptyString(
          json,
          'recipient_transaction_id',
        );
    final rawCurrency = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'currency_code',
    );
    final currencyCode = rawCurrency.trim().toUpperCase();
    if (!RemoteBankAccountRecord._currencyPattern.hasMatch(currencyCode)) {
      throw const FormatException(
        'Invalid currency_code in transfer_funds response.',
      );
    }
    final fractionalDigits = RemoteBankAccountRecord._parseFractionalDigits(
      json['fractional_digits'],
    );
    final amountMinorUnits = RemoteBankAccountRecord._parseBalanceMinorUnits(
      json['amount_minor_units'],
    );
    if (amountMinorUnits <= 0) {
      throw const FormatException(
        'amount_minor_units in transfer_funds response must be positive.',
      );
    }
    final senderBalanceMinorUnits =
        RemoteBankAccountRecord._parseBalanceMinorUnits(
          json['sender_balance_minor_units'],
        );
    final performedByUserId = RemoteBankAccountRecord._requireNonEmptyString(
      json,
      'performed_by_user_id',
    );
    final createdAt = RemoteBankAccountRecord._parseTimestamp(
      json,
      'created_at',
    );

    try {
      Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
      Money.fromMinorUnits(
        senderBalanceMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid transfer_funds monetary metadata: $error');
    }

    return RemoteTransferReceiptRecord(
      transferId: transferId,
      senderAccountId: senderAccountId,
      senderAccountNumber: senderAccountNumber,
      recipientAccountNumber: recipientAccountNumber,
      senderTransactionId: senderTransactionId,
      recipientTransactionId: recipientTransactionId,
      amountMinorUnits: amountMinorUnits,
      senderBalanceMinorUnits: senderBalanceMinorUnits,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
      performedByUserId: performedByUserId,
      createdAt: createdAt,
    );
  }

  TransferReceipt toDomain() {
    return TransferReceipt(
      transferId: transferId,
      senderAccountId: senderAccountId,
      recipientAccountId: null,
      recipientAccountNumber: recipientAccountNumber,
      senderTransactionId: senderTransactionId,
      recipientTransactionId: recipientTransactionId,
      amount: Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      createdAt: createdAt,
    );
  }
}
