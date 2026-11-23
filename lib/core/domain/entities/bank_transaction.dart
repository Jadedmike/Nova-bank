import '../money.dart';

/// Classification of an immutable account ledger entry.
enum BankTransactionType {
  /// Incoming cash or funds deposit.
  deposit,

  /// Outgoing cash or funds withdrawal.
  withdrawal,

  /// Outgoing side of an account-to-account transfer.
  transferDebit,

  /// Incoming side of an account-to-account transfer.
  transferCredit,
}

/// Immutable ledger entry belonging to a single [BankAccount].
final class BankTransaction {
  /// Unique non-empty transaction identifier.
  final String id;

  /// Non-empty identifier of the account associated with this entry.
  final String accountId;

  /// Transaction direction/category.
  final BankTransactionType type;

  /// Strictly positive monetary amount of the transaction.
  final Money amount;

  /// Timestamp recording when the transaction occurred.
  final DateTime createdAt;

  /// Optional human-readable or counterparty description.
  final String? description;

  const BankTransaction._({
    required this.id,
    required this.accountId,
    required this.type,
    required this.amount,
    required this.createdAt,
    this.description,
  });

  /// Creates a [BankTransaction] after validating non-empty [id] and
  /// [accountId] and ensuring [amount] is strictly positive.
  factory BankTransaction({
    required String id,
    required String accountId,
    required BankTransactionType type,
    required Money amount,
    required DateTime createdAt,
    String? description,
  }) {
    if (!amount.isPositive) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Transaction amount must be strictly positive.',
      );
    }

    return BankTransaction._(
      id: _requireNonEmpty(id, 'id'),
      accountId: _requireNonEmpty(accountId, 'accountId'),
      type: type,
      amount: amount,
      createdAt: createdAt,
      description: description,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BankTransaction &&
            other.id == id &&
            other.accountId == accountId &&
            other.type == type &&
            other.amount == amount &&
            other.createdAt == createdAt &&
            other.description == description);
  }

  @override
  int get hashCode =>
      Object.hash(id, accountId, type, amount, createdAt, description);

  @override
  String toString() =>
      'BankTransaction(id: $id, accountId: $accountId, type: $type, '
      'amount: $amount, createdAt: $createdAt, description: $description)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
