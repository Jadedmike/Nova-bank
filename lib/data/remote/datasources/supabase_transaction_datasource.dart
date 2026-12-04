import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/domain/currency_metadata.dart';
import '../../../core/domain/entities/bank_transaction.dart';
import '../../../core/domain/entities/transaction_pagination.dart';
import '../../../core/domain/money.dart';
import '../../../core/domain/repositories/transaction_repository.dart';

/// Strict DTO representing a row returned from `public.transactions`.
final class RemoteBankTransactionRecord {
  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');
  static final RegExp _unsignedIntegerPattern = RegExp(r'^\d+$');

  final String id;
  final String accountId;
  final BankTransactionType type;
  final int amountMinorUnits;
  final String currencyCode;
  final int fractionalDigits;
  final String? description;
  final String status;
  final String? transferId;
  final DateTime createdAt;

  const RemoteBankTransactionRecord({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amountMinorUnits,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.description,
    required this.status,
    required this.transferId,
    required this.createdAt,
  });

  /// Strictly parses a Supabase JSON row into a [RemoteBankTransactionRecord].
  ///
  /// Throws a [FormatException] on missing fields, unsupported types/statuses,
  /// non-positive or non-integer amounts, or malformed timestamps.
  factory RemoteBankTransactionRecord.fromJson(Map<String, dynamic> json) {
    final id = _requireNonEmptyString(json, 'id');
    final accountId = _requireNonEmptyString(json, 'account_id');
    final type = _parseType(json['type']);

    final rawCurrency = _requireNonEmptyString(json, 'currency_code');
    final currencyCode = rawCurrency.trim().toUpperCase();
    if (!_currencyPattern.hasMatch(currencyCode)) {
      throw const FormatException(
        'Invalid currency_code in transaction record.',
      );
    }

    final fractionalDigits = _parseFractionalDigits(json['fractional_digits']);
    final amountMinorUnits = _parsePositiveAmountMinorUnits(
      json['amount_minor_units'],
    );
    final description = _parseOptionalString(json, 'description');
    final status = _parseStatus(json['status']);
    final transferId = _parseOptionalNonEmptyString(json, 'transfer_id');
    final createdAt = _parseTimestamp(json, 'created_at');

    // Enforce schema transfer_id consistency invariant.
    final isTransfer =
        type == BankTransactionType.transferDebit ||
        type == BankTransactionType.transferCredit;
    if (isTransfer && transferId == null) {
      throw const FormatException(
        'Transfer transaction record must include a non-null transfer_id.',
      );
    }
    if (!isTransfer && transferId != null) {
      throw const FormatException(
        'Non-transfer transaction record must have a null transfer_id.',
      );
    }

    // Validate Money bounds and currency metadata eagerly at the boundary.
    try {
      Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid transaction monetary metadata: $error');
    }

    return RemoteBankTransactionRecord(
      id: id,
      accountId: accountId,
      type: type,
      amountMinorUnits: amountMinorUnits,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
      description: description,
      status: status,
      transferId: transferId,
      createdAt: createdAt,
    );
  }

  /// Converts this validated record into a domain [BankTransaction].
  BankTransaction toDomain() {
    return BankTransaction(
      id: id,
      accountId: accountId,
      type: type,
      amount: Money.fromMinorUnits(
        amountMinorUnits,
        currencyCode: currencyCode,
        fractionalDigits: fractionalDigits,
      ),
      createdAt: createdAt,
      description: description,
    );
  }

  static String _requireNonEmptyString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing or invalid string field "$key".');
    }
    return value.trim();
  }

  static String? _parseOptionalString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) {
      return null;
    }
    if (value is! String) {
      throw FormatException('Invalid nullable string field "$key".');
    }
    return value;
  }

  static String? _parseOptionalNonEmptyString(
    Map<String, dynamic> json,
    String key,
  ) {
    final value = json[key];
    if (value == null) {
      return null;
    }
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Invalid optional identifier field "$key".');
    }
    return value.trim();
  }

  static BankTransactionType _parseType(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid transaction type.');
    }
    return switch (value.trim()) {
      'deposit' => BankTransactionType.deposit,
      'withdrawal' => BankTransactionType.withdrawal,
      'transfer_debit' => BankTransactionType.transferDebit,
      'transfer_credit' => BankTransactionType.transferCredit,
      _ => throw FormatException('Unsupported transaction type: "$value".'),
    };
  }

  static String _parseStatus(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid transaction status.');
    }
    final normalized = value.trim();
    if (normalized != 'completed') {
      throw FormatException('Unsupported transaction status: "$value".');
    }
    return normalized;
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

  static int _parsePositiveAmountMinorUnits(Object? value) {
    final BigInt parsed;
    if (value is int) {
      parsed = BigInt.from(value);
    } else if (value is String) {
      final trimmed = value.trim();
      if (!_unsignedIntegerPattern.hasMatch(trimmed)) {
        throw const FormatException(
          'amount_minor_units string must be an exact positive integer.',
        );
      }
      parsed = BigInt.parse(trimmed);
    } else {
      throw const FormatException(
        'amount_minor_units must be an integer or exact integer string.',
      );
    }

    if (parsed <= BigInt.zero ||
        parsed > BigInt.from(Money.maxSafeMinorUnits)) {
      throw const FormatException(
        'amount_minor_units must be between 1 and 9007199254740991.',
      );
    }

    return parsed.toInt();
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

/// Page of validated [RemoteBankTransactionRecord] items returned by
/// [SupabaseTransactionDataSource.getTransactionsPage].
final class RemoteTransactionPageResult {
  final List<RemoteBankTransactionRecord> records;
  final TransactionCursor? nextCursor;
  final bool hasMore;

  const RemoteTransactionPageResult({
    required this.records,
    required this.nextCursor,
    required this.hasMore,
  });
}

/// Thin remote datasource wrapping the injected [supabase.SupabaseClient] for
/// RLS-enforced, keyset-paginated reads on `public.transactions`.
///
/// Never performs direct writes, never accesses Mock storage, and delegates
/// session refresh/deduplication to GoTrue's `auth.getSession()`.
class SupabaseTransactionDataSource {
  /// Exact column projection selected from `public.transactions`.
  static const String transactionColumns =
      'id, account_id, type, amount_minor_units, currency_code, '
      'fractional_digits, description, status, transfer_id, created_at';

  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final supabase.SupabaseClient _client;

  const SupabaseTransactionDataSource({required supabase.SupabaseClient client})
    : _client = client;

  /// Fetches a keyset-paginated page of transactions for [accountId] visible to
  /// the authenticated user under RLS, ordered by `created_at DESC, id DESC`
  /// (matching `idx_transactions_account_created_id`).
  Future<RemoteTransactionPageResult> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    await _requireActiveSession();

    final trimmedAccountId = accountId.trim();
    if (trimmedAccountId.isEmpty) {
      throw const FormatException('accountId cannot be empty.');
    }
    if (limit < TransactionRepository.minPageLimit ||
        limit > TransactionRepository.maxPageLimit) {
      throw const FormatException('limit must be between 1 and 100.');
    }

    var query = _client
        .from('transactions')
        .select(transactionColumns)
        .eq('account_id', trimmedAccountId);

    if (cursor != null) {
      if (!_uuidPattern.hasMatch(cursor.id)) {
        throw const FormatException(
          'Transaction cursor id must be a valid UUID.',
        );
      }
      final cursorIso = cursor.createdAt.toUtc().toIso8601String();
      query = query.or(
        'created_at.lt.$cursorIso,and(created_at.eq.$cursorIso,id.lt.${cursor.id})',
      );
    }

    final response = await query
        .order('created_at', ascending: false)
        .order('id', ascending: false)
        .limit(limit + 1);

    final decoded = response
        .map<RemoteBankTransactionRecord>(
          (row) => RemoteBankTransactionRecord.fromJson(
            Map<String, dynamic>.from(row),
          ),
        )
        .toList(growable: false);

    final hasMore = decoded.length > limit;
    final pageRecords = hasMore ? decoded.sublist(0, limit) : decoded;
    final nextCursor = hasMore
        ? TransactionCursor(
            createdAt: pageRecords.last.createdAt,
            id: pageRecords.last.id,
          )
        : null;

    return RemoteTransactionPageResult(
      records: List<RemoteBankTransactionRecord>.unmodifiable(pageRecords),
      nextCursor: nextCursor,
      hasMore: hasMore,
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
