import '../money.dart';

/// Lifecycle status of a [BankAccount].
enum BankAccountStatus {
  /// Account is open and eligible for normal operations.
  active,

  /// Account is temporarily restricted.
  frozen,

  /// Account is permanently closed.
  closed,
}

/// Immutable domain entity representing a bank account owned by a [User].
final class BankAccount {
  /// Unique non-empty internal bank account identifier (for example, a UUID in
  /// Remote Mode or a deterministic mock ID in Mock Mode).
  final String id;

  /// Non-empty identifier of the owning user.
  final String ownerUserId;

  /// User-facing account number (for example, `'NB-100001'`), distinct from the
  /// internal surrogate [id].
  final String accountNumber;

  /// Current account balance represented as an exact [Money] value object.
  final Money balance;

  /// Lifecycle status of the account.
  final BankAccountStatus status;

  const BankAccount._({
    required this.id,
    required this.ownerUserId,
    required this.accountNumber,
    required this.balance,
    required this.status,
  });

  /// Creates a [BankAccount] after validating non-empty [id], [ownerUserId],
  /// and [accountNumber].
  factory BankAccount({
    required String id,
    required String ownerUserId,
    required String accountNumber,
    required Money balance,
    BankAccountStatus status = BankAccountStatus.active,
  }) {
    return BankAccount._(
      id: _requireNonEmpty(id, 'id'),
      ownerUserId: _requireNonEmpty(ownerUserId, 'ownerUserId'),
      accountNumber: _requireNonEmpty(accountNumber, 'accountNumber'),
      balance: balance,
      status: status,
    );
  }

  /// Returns a copy of this [BankAccount] with the provided fields replaced.
  BankAccount copyWith({
    String? id,
    String? ownerUserId,
    String? accountNumber,
    Money? balance,
    BankAccountStatus? status,
  }) {
    return BankAccount(
      id: id ?? this.id,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      accountNumber: accountNumber ?? this.accountNumber,
      balance: balance ?? this.balance,
      status: status ?? this.status,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BankAccount &&
            other.id == id &&
            other.ownerUserId == ownerUserId &&
            other.accountNumber == accountNumber &&
            other.balance == balance &&
            other.status == status);
  }

  @override
  int get hashCode =>
      Object.hash(id, ownerUserId, accountNumber, balance, status);

  @override
  String toString() =>
      'BankAccount(id: $id, ownerUserId: $ownerUserId, '
      'accountNumber: $accountNumber, balance: $balance, status: $status)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
