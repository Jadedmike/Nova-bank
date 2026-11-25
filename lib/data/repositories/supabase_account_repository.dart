import '../../app/backend_mode.dart';
import '../../core/domain/entities/bank_account.dart';
import '../../core/domain/entities/transfer_receipt.dart';
import '../../core/domain/money.dart';
import '../../core/domain/repositories/account_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../remote/datasources/supabase_account_datasource.dart';
import '../remote/supabase/supabase_error_mapper.dart';

/// Remote [AccountRepository] backed by [SupabaseAccountDataSource].
///
/// Implements RLS-enforced account reads and primary account provisioning via
/// PostgreSQL RPC. Balance-mutating operations (`deposit`, `withdraw`,
/// `transfer`) are intentionally unavailable until PHASE-03.5 financial RPCs
/// are implemented and return typed [Failure] results without invoking Mock
/// storage or backend mutations.
class SupabaseAccountRepository implements AccountRepository {
  final SupabaseAccountDataSource _dataSource;

  const SupabaseAccountRepository({
    required SupabaseAccountDataSource dataSource,
  }) : _dataSource = dataSource;

  @override
  Future<Result<List<BankAccount>>> getAccounts() async {
    try {
      final records = await _dataSource.getAccounts();
      return Success<List<BankAccount>>(
        List<BankAccount>.unmodifiable(
          records.map((record) => record.toDomain()),
        ),
      );
    } on Exception catch (error, stackTrace) {
      return Failure<List<BankAccount>>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'get_accounts',
        ),
      );
    }
  }

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async {
    final trimmedId = accountId.trim();
    if (trimmedId.isEmpty) {
      return const Failure<BankAccount>(
        ValidationFailure(field: 'accountId', code: 'empty'),
      );
    }

    try {
      final record = await _dataSource.getAccountById(accountId: trimmedId);
      if (record == null) {
        return Failure<BankAccount>(
          NotFoundFailure(resource: 'account', identifier: trimmedId),
        );
      }
      return Success<BankAccount>(record.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<BankAccount>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'accountId',
        ),
      );
    }
  }

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    try {
      final records = await _dataSource.getAccounts();
      if (records.isEmpty) {
        return const Success<BankAccount?>(null);
      }
      return Success<BankAccount?>(records.first.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<BankAccount?>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'get_current_account',
        ),
      );
    }
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    try {
      final record = await _dataSource.provisionPrimaryAccount(
        currencyCode: currencyCode,
      );
      return Success<BankAccount>(record.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<BankAccount>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'provision_primary_account',
        ),
      );
    }
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) async {
    return const Failure<BankAccount>(
      UnexpectedFailure(
        cause: RemoteBackendUnavailableException(
          'Remote deposit RPC is not implemented yet.',
        ),
      ),
    );
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async {
    return const Failure<BankAccount>(
      UnexpectedFailure(
        cause: RemoteBackendUnavailableException(
          'Remote withdraw RPC is not implemented yet.',
        ),
      ),
    );
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async {
    return const Failure<TransferReceipt>(
      UnexpectedFailure(
        cause: RemoteBackendUnavailableException(
          'Remote transfer RPC is not implemented yet.',
        ),
      ),
    );
  }
}
