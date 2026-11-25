import '../../errors/result.dart';
import '../entities/bank_transaction.dart';
import '../entities/transaction_pagination.dart';

/// Domain contract for querying immutable account transaction history.
abstract interface class TransactionRepository {
  /// Default number of transactions requested per page.
  static const int defaultPageLimit = 20;

  /// Minimum allowed page size.
  static const int minPageLimit = 1;

  /// Maximum allowed page size.
  static const int maxPageLimit = 100;

  /// Returns domain [BankTransaction] records for [accountId] owned by the
  /// active user, ordered by `createdAt` descending, then `id` descending.
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  });

  /// Returns a deterministically ordered page of [BankTransaction] records for
  /// [accountId] owned by the active user (`createdAt` descending, then `id`
  /// descending).
  ///
  /// [limit] must be within `[minPageLimit, maxPageLimit]`. Pass [cursor] from
  /// the previous [TransactionPage.nextCursor] to fetch the next page without
  /// duplicates.
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = defaultPageLimit,
    TransactionCursor? cursor,
  });
}
