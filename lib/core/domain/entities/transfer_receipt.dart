import '../money.dart';

/// Immutable receipt confirming an atomic two-sided account transfer.
final class TransferReceipt {
  /// Unique identifier of the transfer operation.
  final String transferId;

  /// Identifier of the debited sender account.
  final String senderAccountId;

  /// Internal identifier of the credited recipient account when available
  /// (populated in Mock Mode; `null` in Remote Mode where the server
  /// intentionally withholds the recipient's internal UUID).
  final String? recipientAccountId;

  /// Public account number (`NB-...`) of the credited recipient account.
  final String recipientAccountNumber;

  /// Identifier of the debit transaction recorded on the sender ledger.
  final String senderTransactionId;

  /// Identifier of the credit transaction recorded on the recipient ledger.
  final String recipientTransactionId;

  /// Strictly positive transferred [Money] amount.
  final Money amount;

  /// Timestamp recording when the transfer completed.
  final DateTime createdAt;

  const TransferReceipt._({
    required this.transferId,
    required this.senderAccountId,
    required this.recipientAccountId,
    required this.recipientAccountNumber,
    required this.senderTransactionId,
    required this.recipientTransactionId,
    required this.amount,
    required this.createdAt,
  });

  /// Creates a [TransferReceipt] after validating all required identifiers,
  /// ensuring sender and recipient accounts differ when [recipientAccountId] is
  /// provided, and ensuring [amount] is strictly positive.
  factory TransferReceipt({
    required String transferId,
    required String senderAccountId,
    String? recipientAccountId,
    required String recipientAccountNumber,
    required String senderTransactionId,
    required String recipientTransactionId,
    required Money amount,
    required DateTime createdAt,
  }) {
    final validTransferId = _requireNonEmpty(transferId, 'transferId');
    final validSenderAccountId = _requireNonEmpty(
      senderAccountId,
      'senderAccountId',
    );
    final validRecipientAccountId = recipientAccountId == null
        ? null
        : _requireNonEmpty(recipientAccountId, 'recipientAccountId');
    final validRecipientAccountNumber = _requireNonEmpty(
      recipientAccountNumber,
      'recipientAccountNumber',
    );
    final validSenderTransactionId = _requireNonEmpty(
      senderTransactionId,
      'senderTransactionId',
    );
    final validRecipientTransactionId = _requireNonEmpty(
      recipientTransactionId,
      'recipientTransactionId',
    );

    if (validRecipientAccountId != null &&
        validSenderAccountId.trim() == validRecipientAccountId.trim()) {
      throw ArgumentError(
        'senderAccountId and recipientAccountId must differ.',
      );
    }

    if (!amount.isPositive) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Transfer amount must be strictly positive.',
      );
    }

    return TransferReceipt._(
      transferId: validTransferId,
      senderAccountId: validSenderAccountId,
      recipientAccountId: validRecipientAccountId,
      recipientAccountNumber: validRecipientAccountNumber,
      senderTransactionId: validSenderTransactionId,
      recipientTransactionId: validRecipientTransactionId,
      amount: amount,
      createdAt: createdAt,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TransferReceipt &&
            other.transferId == transferId &&
            other.senderAccountId == senderAccountId &&
            other.recipientAccountId == recipientAccountId &&
            other.recipientAccountNumber == recipientAccountNumber &&
            other.senderTransactionId == senderTransactionId &&
            other.recipientTransactionId == recipientTransactionId &&
            other.amount == amount &&
            other.createdAt == createdAt);
  }

  @override
  int get hashCode => Object.hash(
    transferId,
    senderAccountId,
    recipientAccountId,
    recipientAccountNumber,
    senderTransactionId,
    recipientTransactionId,
    amount,
    createdAt,
  );

  @override
  String toString() =>
      'TransferReceipt(transferId: $transferId, '
      'senderAccountId: $senderAccountId, '
      'recipientAccountId: $recipientAccountId, '
      'recipientAccountNumber: $recipientAccountNumber, amount: $amount, '
      'createdAt: $createdAt)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
