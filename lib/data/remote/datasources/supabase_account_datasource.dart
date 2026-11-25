import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/domain/currency_metadata.dart';
import '../../../core/domain/entities/bank_account.dart';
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

  Future<void> _requireActiveSession() async {
    final session = await _client.auth.getSession();
    if (session == null ||
        session.isExpired ||
        session.user.id.trim().isEmpty) {
      throw supabase.AuthSessionMissingException();
    }
  }
}
