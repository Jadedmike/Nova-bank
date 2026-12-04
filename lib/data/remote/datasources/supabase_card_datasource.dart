import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/domain/entities/virtual_card.dart';

/// Strict DTO representing a row returned from `public.virtual_cards`,
/// `public.create_virtual_card`, or `public.set_virtual_card_status`.
///
/// Never parses or expects any CVV column; display-only demo CVV is derived
/// purely in the domain layer.
final class RemoteVirtualCardRecord {
  final String id;
  final String ownerUserId;
  final String accountId;
  final VirtualCardKind kind;
  final String? cardholderName;
  final String displayNumber;
  final String last4;
  final int expiryMonth;
  final int expiryYear;
  final VirtualCardStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;

  const RemoteVirtualCardRecord({
    required this.id,
    required this.ownerUserId,
    required this.accountId,
    required this.kind,
    required this.cardholderName,
    required this.displayNumber,
    required this.last4,
    required this.expiryMonth,
    required this.expiryYear,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Strictly parses a Supabase JSON row into a [RemoteVirtualCardRecord].
  ///
  /// Throws a [FormatException] on missing fields, unsupported enum values,
  /// malformed identifiers, or domain invariant violations.
  factory RemoteVirtualCardRecord.fromJson(Map<String, dynamic> json) {
    final id = _requireNonEmptyString(json, 'id');
    final ownerUserId = _requireNonEmptyString(json, 'owner_user_id');
    final accountId = _requireNonEmptyString(json, 'account_id');
    final kind = _parseKind(json['card_kind']);
    final cardholderName = _parseNullableString(json, 'cardholder_name');
    final displayNumber = _requireNonEmptyString(json, 'display_number');
    final last4 = _requireNonEmptyString(json, 'last4');
    final expiryMonth = _requireInt(json, 'expiry_month');
    final expiryYear = _requireInt(json, 'expiry_year');
    final status = _parseStatus(json['status']);
    final createdAt = _parseTimestamp(json, 'created_at');
    final updatedAt = _parseTimestamp(json, 'updated_at');

    // Eagerly enforce all VirtualCard domain invariants at the remote boundary.
    try {
      VirtualCard(
        id: id,
        ownerUserId: ownerUserId,
        accountId: accountId,
        kind: kind,
        cardholderName: cardholderName,
        displayNumber: displayNumber,
        last4: last4,
        expiryMonth: expiryMonth,
        expiryYear: expiryYear,
        status: status,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
    } on ArgumentError catch (error) {
      throw FormatException('Invalid virtual card record: $error');
    }

    return RemoteVirtualCardRecord(
      id: id,
      ownerUserId: ownerUserId,
      accountId: accountId,
      kind: kind,
      cardholderName: cardholderName,
      displayNumber: displayNumber,
      last4: last4,
      expiryMonth: expiryMonth,
      expiryYear: expiryYear,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  /// Converts this validated record into a domain [VirtualCard].
  VirtualCard toDomain() {
    return VirtualCard(
      id: id,
      ownerUserId: ownerUserId,
      accountId: accountId,
      kind: kind,
      cardholderName: cardholderName,
      displayNumber: displayNumber,
      last4: last4,
      expiryMonth: expiryMonth,
      expiryYear: expiryYear,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  static String _requireNonEmptyString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('Missing or invalid string field "$key".');
    }
    return value.trim();
  }

  static String? _parseNullableString(Map<String, dynamic> json, String key) {
    if (!json.containsKey(key) || json[key] == null) {
      return null;
    }
    final value = json[key];
    if (value is! String) {
      throw FormatException('Field "$key" must be a string or null.');
    }
    return value;
  }

  static int _requireInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int) {
      throw FormatException('Field "$key" must be an integer.');
    }
    return value;
  }

  static VirtualCardKind _parseKind(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid card_kind field.');
    }
    return switch (value.trim()) {
      'default' => VirtualCardKind.defaultCard,
      'custom' => VirtualCardKind.custom,
      _ => throw FormatException('Unsupported virtual card kind: "$value".'),
    };
  }

  static VirtualCardStatus _parseStatus(Object? value) {
    if (value is! String) {
      throw const FormatException('Missing or invalid status field.');
    }
    return switch (value.trim()) {
      'active' => VirtualCardStatus.active,
      'frozen' => VirtualCardStatus.frozen,
      'closed' => VirtualCardStatus.closed,
      _ => throw FormatException('Unsupported virtual card status: "$value".'),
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
/// RLS-enforced `public.virtual_cards` reads and `SECURITY DEFINER` RPCs
/// (`public.create_virtual_card`, `public.set_virtual_card_status`).
///
/// Never performs direct `INSERT`, `UPDATE`, or `DELETE` writes on
/// `public.virtual_cards`, never accesses Mock storage, and never selects or
/// expects any CVV column.
class SupabaseCardDataSource {
  /// Exact column projection selected from `public.virtual_cards`.
  static const String cardColumns =
      'id, owner_user_id, account_id, card_kind, cardholder_name, '
      'display_number, last4, expiry_month, expiry_year, status, '
      'created_at, updated_at';

  final supabase.SupabaseClient _client;

  const SupabaseCardDataSource({required supabase.SupabaseClient client})
    : _client = client;

  /// Fetches all virtual cards visible to the authenticated user under RLS,
  /// ordered deterministically by `created_at ASC, id ASC`.
  Future<List<RemoteVirtualCardRecord>> getCards() async {
    await _requireActiveSession();

    final response = await _client
        .from('virtual_cards')
        .select(cardColumns)
        .order('created_at', ascending: true)
        .order('id', ascending: true);

    return response
        .map<RemoteVirtualCardRecord>(
          (row) =>
              RemoteVirtualCardRecord.fromJson(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  /// Invokes `public.create_virtual_card` via PostgREST RPC and strictly
  /// parses the returned composite row.
  Future<RemoteVirtualCardRecord> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    await _requireActiveSession();

    final dynamic response = await _client.rpc(
      'create_virtual_card',
      params: <String, dynamic>{
        'p_account_id': accountId.trim(),
        'p_cardholder_name': cardholderName,
        'p_idempotency_key': idempotencyKey.trim(),
      },
    );

    return _parseSingleRpcCard(response, rpcName: 'create_virtual_card');
  }

  /// Invokes `public.set_virtual_card_status` via PostgREST RPC and strictly
  /// parses the returned composite row.
  Future<RemoteVirtualCardRecord> setCardStatus({
    required String cardId,
    required String status,
    required String idempotencyKey,
  }) async {
    await _requireActiveSession();

    final dynamic response = await _client.rpc(
      'set_virtual_card_status',
      params: <String, dynamic>{
        'p_card_id': cardId.trim(),
        'p_status': status.trim().toLowerCase(),
        'p_idempotency_key': idempotencyKey.trim(),
      },
    );

    return _parseSingleRpcCard(response, rpcName: 'set_virtual_card_status');
  }

  static RemoteVirtualCardRecord _parseSingleRpcCard(
    dynamic response, {
    required String rpcName,
  }) {
    if (response is Map) {
      return RemoteVirtualCardRecord.fromJson(
        Map<String, dynamic>.from(response),
      );
    }
    if (response is List && response.length == 1 && response.first is Map) {
      return RemoteVirtualCardRecord.fromJson(
        Map<String, dynamic>.from(response.first as Map),
      );
    }
    throw FormatException(
      'Expected a single virtual card object from $rpcName RPC.',
    );
  }

  Future<void> _requireActiveSession() async {
    final session = await _client.auth.getSession();
    if (session == null || session.isExpired) {
      throw supabase.AuthSessionMissingException();
    }
  }
}
