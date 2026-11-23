import '../money.dart';

/// Immutable domain entity representing a bank account owned by a [User].
final class BankAccount {
  /// Unique non-empty bank account identifier.
  final String id;

  /// Non-empty identifier of the owning user.
  final String ownerUserId;

  /// Current account balance represented as an exact [Money] value object.
  final Money balance;

  const BankAccount._({
    required this.id,
    required this.ownerUserId,
    required this.balance,
  });

  /// Creates a [BankAccount] after validating non-empty [id] and
  /// [ownerUserId].
  factory BankAccount({
    required String id,
    required String ownerUserId,
    required Money balance,
  }) {
    return BankAccount._(
      id: _requireNonEmpty(id, 'id'),
      ownerUserId: _requireNonEmpty(ownerUserId, 'ownerUserId'),
      balance: balance,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BankAccount &&
            other.id == id &&
            other.ownerUserId == ownerUserId &&
            other.balance == balance);
  }

  @override
  int get hashCode => Object.hash(id, ownerUserId, balance);

  @override
  String toString() =>
      'BankAccount(id: $id, ownerUserId: $ownerUserId, balance: $balance)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
