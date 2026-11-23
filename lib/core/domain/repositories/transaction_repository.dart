import '../../errors/result.dart';
import '../entities/bank_transaction.dart';

/// Domain contract for querying immutable account transaction history.
abstract interface class TransactionRepository {
  /// Returns domain [BankTransaction] records for [accountId] owned by the
  /// active user.
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  });
}
