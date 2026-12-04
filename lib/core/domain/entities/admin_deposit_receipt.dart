import '../money.dart';

/// Immutable confirmation receipt returned by an Admin-only deposit operation.
///
/// Reflects the minimal confirmation payload returned by the server without
/// fabricating target internal account UUIDs or owner identifiers.
final class AdminDepositReceipt {
  /// Unique non-empty identifier of the recorded deposit ledger entry.
  final String transactionId;

  /// Public account number (`NB-...`) of the credited account.
  final String accountNumber;

  /// Strictly positive deposited [Money] amount.
  final Money amount;

  /// Resulting account balance after the deposit.
  final Money balance;

  /// Authenticated Admin user identifier attributed as the operation actor.
  final String performedByUserId;

  /// Timestamp recording when the deposit completed.
  final DateTime createdAt;

  const AdminDepositReceipt._({
    required this.transactionId,
    required this.accountNumber,
    required this.amount,
    required this.balance,
    required this.performedByUserId,
    required this.createdAt,
  });

  /// Creates an [AdminDepositReceipt] after validating all required identifiers,
  /// ensuring [amount] is strictly positive, [balance] is non-negative, and both
  /// share the same currency code and fractional precision.
  factory AdminDepositReceipt({
    required String transactionId,
    required String accountNumber,
    required Money amount,
    required Money balance,
    required String performedByUserId,
    required DateTime createdAt,
  }) {
    final validTxId = _requireNonEmpty(transactionId, 'transactionId');
    final validAccountNumber = _requireNonEmpty(accountNumber, 'accountNumber');
    final validActorId = _requireNonEmpty(
      performedByUserId,
      'performedByUserId',
    );

    if (!amount.isPositive) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Deposit amount must be strictly positive.',
      );
    }

    if (balance.isNegative) {
      throw ArgumentError.value(
        balance,
        'balance',
        'Resulting balance cannot be negative.',
      );
    }

    if (amount.currencyCode != balance.currencyCode ||
        amount.fractionalDigits != balance.fractionalDigits) {
      throw ArgumentError(
        'Deposit amount currency (${amount.currencyCode}/${amount.fractionalDigits}) '
        'must match resulting balance currency (${balance.currencyCode}/${balance.fractionalDigits}).',
      );
    }

    return AdminDepositReceipt._(
      transactionId: validTxId,
      accountNumber: validAccountNumber,
      amount: amount,
      balance: balance,
      performedByUserId: validActorId,
      createdAt: createdAt,
    );
  }

  /// Normalized uppercase 3-letter currency code of the deposit.
  String get currencyCode => amount.currencyCode;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is AdminDepositReceipt &&
            other.transactionId == transactionId &&
            other.accountNumber == accountNumber &&
            other.amount == amount &&
            other.balance == balance &&
            other.performedByUserId == performedByUserId &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(
    transactionId,
    accountNumber,
    amount,
    balance,
    performedByUserId,
    createdAt,
  );

  @override
  String toString() =>
      'AdminDepositReceipt(transactionId: $transactionId, '
      'accountNumber: $accountNumber, amount: $amount, balance: $balance, '
      'performedByUserId: $performedByUserId, createdAt: $createdAt)';

  static String _requireNonEmpty(String value, String name) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return trimmed;
  }
}
