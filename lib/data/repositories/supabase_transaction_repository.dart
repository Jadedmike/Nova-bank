import '../../core/domain/entities/bank_transaction.dart';
import '../../core/domain/entities/transaction_pagination.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../remote/datasources/supabase_transaction_datasource.dart';
import '../remote/supabase/supabase_error_mapper.dart';

/// Remote [TransactionRepository] backed by [SupabaseTransactionDataSource].
///
/// Implements RLS-enforced, keyset-paginated transaction history reads ordered
/// deterministically by `created_at DESC, id DESC`. Never falls back to Mock
/// storage and catches [Exception] only so Dart [Error] defects propagate.
class SupabaseTransactionRepository implements TransactionRepository {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final SupabaseTransactionDataSource _dataSource;

  const SupabaseTransactionRepository({
    required SupabaseTransactionDataSource dataSource,
  }) : _dataSource = dataSource;

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async {
    final pageResult = await getTransactionsPage(
      accountId: accountId,
      limit: TransactionRepository.maxPageLimit,
    );

    return switch (pageResult) {
      Success<TransactionPage>(:final value) => Success<List<BankTransaction>>(
        value.items,
      ),
      Failure<TransactionPage>(:final failure) =>
        Failure<List<BankTransaction>>(failure),
    };
  }

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    final trimmedAccountId = accountId.trim();
    if (trimmedAccountId.isEmpty) {
      return const Failure<TransactionPage>(
        ValidationFailure(field: 'accountId', code: 'empty'),
      );
    }

    if (limit < TransactionRepository.minPageLimit ||
        limit > TransactionRepository.maxPageLimit) {
      return const Failure<TransactionPage>(
        ValidationFailure(field: 'limit', code: 'out_of_range'),
      );
    }

    if (cursor != null && !_uuidPattern.hasMatch(cursor.id)) {
      return const Failure<TransactionPage>(
        ValidationFailure(field: 'cursor', code: 'invalid_cursor'),
      );
    }

    try {
      final result = await _dataSource.getTransactionsPage(
        accountId: trimmedAccountId,
        limit: limit,
        cursor: cursor,
      );

      final items = result.records
          .map((record) => record.toDomain())
          .toList(growable: false);

      return Success<TransactionPage>(
        TransactionPage(
          items: items,
          nextCursor: result.nextCursor,
          hasMore: result.hasMore,
        ),
      );
    } on Exception catch (error, stackTrace) {
      return Failure<TransactionPage>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'get_transactions_page',
        ),
      );
    }
  }
}
