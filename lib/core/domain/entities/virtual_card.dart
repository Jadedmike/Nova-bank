/// Classification distinguishing the pre-created default virtual card from
/// user-created custom virtual cards.
enum VirtualCardKind {
  /// Automatically provisioned default virtual card (never displays a
  /// cardholder name).
  defaultCard,

  /// User-created custom virtual card (always displays the normalized
  /// cardholder name).
  custom,
}

/// Lifecycle status of a [VirtualCard].
enum VirtualCardStatus {
  /// Card is active and usable for demonstrative display.
  active,

  /// Card is temporarily frozen by the user.
  frozen,

  /// Card is permanently closed and cannot change status.
  closed,
}

/// Immutable domain entity representing a demonstrative virtual card associated
/// with a [BankAccount] owned by an authenticated user.
///
/// All card numbers and display-only demo CVVs are synthetic demonstration
/// values — never real payment credentials or issued Visa/Mastercard PANs.
final class VirtualCard {
  /// Minimum allowed trimmed character length for a custom cardholder name.
  static const int minCardholderNameLength = 2;

  /// Maximum allowed trimmed character length for a custom cardholder name.
  static const int maxCardholderNameLength = 64;

  /// Minimum valid calendar expiry month.
  static const int minExpiryMonth = 1;

  /// Maximum valid calendar expiry month.
  static const int maxExpiryMonth = 12;

  /// Minimum valid expiry year matching PostgreSQL constraint
  /// `virtual_cards_expiry_year_range`.
  static const int minExpiryYear = 2025;

  /// Maximum valid expiry year matching PostgreSQL constraint
  /// `virtual_cards_expiry_year_range`.
  static const int maxExpiryYear = 2100;

  /// Synthetic non-payment display number pattern matching PostgreSQL
  /// constraint `virtual_cards_display_number_format`.
  static final RegExp displayNumberPattern = RegExp(
    r'^NV-DEMO-[0-9]{4}-[0-9]{4}$',
  );

  /// Four-digit suffix pattern matching PostgreSQL constraint
  /// `virtual_cards_last4_consistency`.
  static final RegExp last4Pattern = RegExp(r'^[0-9]{4}$');

  /// Leading/trailing Unicode whitespace characters stripped consistently with
  /// the PostgreSQL `btrim` policy in `virtual_cards_cardholder_kind_consistency`.
  static final RegExp _leadingTrimWhitespace = RegExp(
    r'^[ \u0009\u000A\u000B\u000C\u000D\u0085\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]+',
  );
  static final RegExp _trailingTrimWhitespace = RegExp(
    r'[ \u0009\u000A\u000B\u000C\u000D\u0085\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]+$',
  );

  /// Control and zero-width characters rejected consistently with the
  /// PostgreSQL `virtual_cards_cardholder_kind_consistency` constraint.
  static final RegExp _forbiddenNameChars = RegExp(
    r'[\u0000-\u001F\u007F-\u009F\u200B-\u200D\uFEFF]',
  );

  /// Unique non-empty internal virtual card identifier (UUID in Remote Mode or
  /// deterministic mock ID in Mock Mode).
  final String id;

  /// Non-empty identifier of the owning user.
  final String ownerUserId;

  /// Non-empty identifier of the linked bank account.
  final String accountId;

  /// Whether this card is the pre-created default card or a user-created
  /// custom card.
  final VirtualCardKind kind;

  /// Cardholder name for custom cards (`null` for default cards).
  final String? cardholderName;

  /// Synthetic non-payment display identifier (`NV-DEMO-XXXX-XXXX`).
  final String displayNumber;

  /// Last four digits of [displayNumber].
  final String last4;

  /// Expiry month (`1`–`12`).
  final int expiryMonth;

  /// Expiry year (`2025`–`2100`).
  final int expiryYear;

  /// Current lifecycle status of this virtual card.
  final VirtualCardStatus status;

  /// Timestamp when the card was created.
  final DateTime createdAt;

  /// Timestamp when the card was last updated.
  final DateTime updatedAt;

  const VirtualCard._({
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

  /// Creates a validated [VirtualCard] enforcing all PostgreSQL schema
  /// invariants at the domain boundary.
  factory VirtualCard({
    required String id,
    required String ownerUserId,
    required String accountId,
    required VirtualCardKind kind,
    String? cardholderName,
    required String displayNumber,
    required String last4,
    required int expiryMonth,
    required int expiryYear,
    VirtualCardStatus status = VirtualCardStatus.active,
    required DateTime createdAt,
    DateTime? updatedAt,
  }) {
    final validId = _requireNonEmpty(id, 'id');
    final validOwnerId = _requireNonEmpty(ownerUserId, 'ownerUserId');
    final validAccountId = _requireNonEmpty(accountId, 'accountId');

    final String? validatedName;
    switch (kind) {
      case VirtualCardKind.defaultCard:
        if (cardholderName != null) {
          throw ArgumentError.value(
            cardholderName,
            'cardholderName',
            'Default virtual cards must have a null cardholderName.',
          );
        }
        validatedName = null;
      case VirtualCardKind.custom:
        if (cardholderName == null) {
          throw ArgumentError.value(
            cardholderName,
            'cardholderName',
            'Custom virtual cards require a non-null cardholderName.',
          );
        }
        final trimmed = normalizeCardholderName(cardholderName);
        if (trimmed != cardholderName || !isValidCardholderName(trimmed)) {
          throw ArgumentError.value(
            cardholderName,
            'cardholderName',
            'Custom cardholderName must be trimmed, 2..64 characters, and '
                'free of control or zero-width characters.',
          );
        }
        validatedName = trimmed;
    }

    if (!displayNumberPattern.hasMatch(displayNumber)) {
      throw ArgumentError.value(
        displayNumber,
        'displayNumber',
        'displayNumber must match synthetic format NV-DEMO-XXXX-XXXX.',
      );
    }

    if (!last4Pattern.hasMatch(last4) || !displayNumber.endsWith(last4)) {
      throw ArgumentError.value(
        last4,
        'last4',
        'last4 must be 4 digits matching the end of displayNumber.',
      );
    }

    if (expiryMonth < minExpiryMonth || expiryMonth > maxExpiryMonth) {
      throw ArgumentError.value(
        expiryMonth,
        'expiryMonth',
        'expiryMonth must be between $minExpiryMonth and $maxExpiryMonth.',
      );
    }

    if (expiryYear < minExpiryYear || expiryYear > maxExpiryYear) {
      throw ArgumentError.value(
        expiryYear,
        'expiryYear',
        'expiryYear must be between $minExpiryYear and $maxExpiryYear.',
      );
    }

    return VirtualCard._(
      id: validId,
      ownerUserId: validOwnerId,
      accountId: validAccountId,
      kind: kind,
      cardholderName: validatedName,
      displayNumber: displayNumber,
      last4: last4,
      expiryMonth: expiryMonth,
      expiryYear: expiryYear,
      status: status,
      createdAt: createdAt,
      updatedAt: updatedAt ?? createdAt,
    );
  }

  /// Strips leading and trailing ASCII and explicit Unicode whitespace
  /// matching the database `btrim` normalization policy.
  static String normalizeCardholderName(String raw) {
    return raw
        .replaceFirst(_leadingTrimWhitespace, '')
        .replaceFirst(_trailingTrimWhitespace, '');
  }

  /// Returns whether a normalized [cardholderName] satisfies length and
  /// character constraints matching PostgreSQL.
  static bool isValidCardholderName(String cardholderName) {
    final normalized = normalizeCardholderName(cardholderName);
    return normalized == cardholderName &&
        normalized.length >= minCardholderNameLength &&
        normalized.length <= maxCardholderNameLength &&
        !_forbiddenNameChars.hasMatch(normalized);
  }

  /// Whether the UI should display [cardholderName] on the card face.
  ///
  /// Always `false` for pre-created default cards and `true` for user-created
  /// custom cards.
  bool get showsCardholderName =>
      kind == VirtualCardKind.custom && cardholderName != null;

  /// Masked synthetic card identifier hiding the middle 4 digits by default
  /// (e.g., `'NV-DEMO-••••-8955'`).
  String get maskedDisplayNumber => 'NV-DEMO-••••-$last4';

  /// Formatted expiration date as `MM/YY` (e.g., `'12/30'`).
  String get formattedExpiry {
    final month = expiryMonth.toString().padLeft(2, '0');
    final year = (expiryYear % 100).toString().padLeft(2, '0');
    return '$month/$year';
  }

  /// Deterministic, display-only 3-digit **demo CVV** derived strictly from
  /// [id] using a pure-Dart 32-bit FNV-1a hash.
  ///
  /// SECURITY NOTICE:
  /// - This value is **for visual UI demonstration only**.
  /// - It is NEVER stored in PostgreSQL, Hive, or any persistent store.
  /// - It is NEVER a real security code and must NEVER be used for payments,
  ///   authentication, or authorization.
  /// - Never log this value or include it in analytics/debugging output.
  String get demoCvv {
    var hash = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    final code = 100 + (hash % 900);
    return code.toString();
  }

  /// Returns a copy of this [VirtualCard] with the provided fields replaced.
  VirtualCard copyWith({
    String? id,
    String? ownerUserId,
    String? accountId,
    VirtualCardKind? kind,
    String? cardholderName,
    bool clearCardholderName = false,
    String? displayNumber,
    String? last4,
    int? expiryMonth,
    int? expiryYear,
    VirtualCardStatus? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return VirtualCard(
      id: id ?? this.id,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      accountId: accountId ?? this.accountId,
      kind: kind ?? this.kind,
      cardholderName: clearCardholderName
          ? null
          : (cardholderName ?? this.cardholderName),
      displayNumber: displayNumber ?? this.displayNumber,
      last4: last4 ?? this.last4,
      expiryMonth: expiryMonth ?? this.expiryMonth,
      expiryYear: expiryYear ?? this.expiryYear,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is VirtualCard &&
            other.id == id &&
            other.ownerUserId == ownerUserId &&
            other.accountId == accountId &&
            other.kind == kind &&
            other.cardholderName == cardholderName &&
            other.displayNumber == displayNumber &&
            other.last4 == last4 &&
            other.expiryMonth == expiryMonth &&
            other.expiryYear == expiryYear &&
            other.status == status &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    ownerUserId,
    accountId,
    kind,
    cardholderName,
    displayNumber,
    last4,
    expiryMonth,
    expiryYear,
    status,
    createdAt,
    updatedAt,
  );

  /// Safe diagnostic string that intentionally excludes [demoCvv] and uses
  /// [maskedDisplayNumber] rather than the full identifier.
  @override
  String toString() =>
      'VirtualCard(id: $id, ownerUserId: $ownerUserId, accountId: $accountId, '
      'kind: $kind, maskedNumber: $maskedDisplayNumber, '
      'expiry: $formattedExpiry, status: $status)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
