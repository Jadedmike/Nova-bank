import '../../core/domain/entities/bank_transaction.dart';
import '../../core/domain/entities/transaction_pagination.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../core/errors/result.dart';
import '../mock_backend/mock_banking_api.dart';

/// Concrete [TransactionRepository] backed by [MockBankingApi].
///
/// Delegates transaction history queries directly to [MockBankingApi] without
/// trimming inputs or duplicating authentication, ownership verification,
/// filtering, sorting, or storage access. Application startup remains
/// responsible for awaiting [MockBankingApi.initialize] before invoking
/// repository operations.
class MockTransactionRepository implements TransactionRepository {
  final MockBankingApi _api;

  /// Creates a [MockTransactionRepository] delegating all operations to [api].
  const MockTransactionRepository({required MockBankingApi api}) : _api = api;

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) {
    return _api.getTransactions(accountId: accountId);
  }

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) {
    return _api.getTransactionsPage(
      accountId: accountId,
      limit: limit,
      cursor: cursor,
    );
  }
}
