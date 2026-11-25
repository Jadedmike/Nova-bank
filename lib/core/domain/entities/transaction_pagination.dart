import 'bank_transaction.dart';

/// Immutable keyset pagination cursor for deterministic transaction history
/// ordered by `createdAt` descending, then `id` descending.
final class TransactionCursor {
  /// Timestamp of the last transaction on the preceding page.
  final DateTime createdAt;

  /// Unique non-empty identifier of the last transaction on the preceding page,
  /// used as a deterministic tie-breaker when timestamps match.
  final String id;

  const TransactionCursor._({required this.createdAt, required this.id});

  /// Creates a [TransactionCursor] after validating a non-empty [id].
  factory TransactionCursor({required DateTime createdAt, required String id}) {
    final trimmedId = id.trim();
    if (trimmedId.isEmpty) {
      throw ArgumentError.value(id, 'id', 'id cannot be empty.');
    }
    return TransactionCursor._(createdAt: createdAt.toUtc(), id: trimmedId);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is TransactionCursor &&
            other.createdAt.isAtSameMomentAs(createdAt) &&
            other.id == id);
  }

  @override
  int get hashCode => Object.hash(createdAt.toUtc(), id);

  @override
  String toString() =>
      'TransactionCursor(createdAt: ${createdAt.toIso8601String()}, id: $id)';
}

/// Immutable page of [BankTransaction] items with keyset pagination metadata.
final class TransactionPage {
  /// Defensively unmodifiable list of transactions for this page, ordered by
  /// `createdAt` descending, then `id` descending.
  final List<BankTransaction> items;

  /// Cursor pointing to the last item of this page when [hasMore] is `true`,
  /// or `null` when no additional pages exist.
  final TransactionCursor? nextCursor;

  /// Whether at least one additional page of older transactions exists.
  final bool hasMore;

  const TransactionPage._({
    required this.items,
    required this.nextCursor,
    required this.hasMore,
  });

  /// Creates an immutable [TransactionPage].
  ///
  /// Throws an [ArgumentError] if [hasMore] is `true` without a [nextCursor]
  /// (or with empty [items]), or if [hasMore] is `false` with a non-null
  /// [nextCursor].
  factory TransactionPage({
    required List<BankTransaction> items,
    TransactionCursor? nextCursor,
    required bool hasMore,
  }) {
    if (hasMore && (items.isEmpty || nextCursor == null)) {
      throw ArgumentError(
        'TransactionPage with hasMore=true must provide non-empty items and a nextCursor.',
      );
    }
    if (!hasMore && nextCursor != null) {
      throw ArgumentError(
        'TransactionPage with hasMore=false must have a null nextCursor.',
      );
    }

    return TransactionPage._(
      items: List<BankTransaction>.unmodifiable(items),
      nextCursor: nextCursor,
      hasMore: hasMore,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! TransactionPage ||
        other.hasMore != hasMore ||
        other.nextCursor != nextCursor ||
        other.items.length != items.length) {
      return false;
    }
    for (var i = 0; i < items.length; i++) {
      if (items[i] != other.items[i]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(Object.hashAll(items), nextCursor, hasMore);

  @override
  String toString() =>
      'TransactionPage(items: ${items.length}, nextCursor: $nextCursor, '
      'hasMore: $hasMore)';
}
