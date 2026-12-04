import '../../core/domain/entities/admin_deposit_receipt.dart';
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
/// Implements RLS-enforced account reads, primary account provisioning,
/// trusted Admin capability discovery, Admin-only deposits, customer
/// withdrawals, and customer-to-customer transfers via PostgreSQL
/// `SECURITY DEFINER` RPCs.
class SupabaseAccountRepository implements AccountRepository {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _accountNumberPattern = RegExp(r'^NB-[0-9]{6,}$');

  final SupabaseAccountDataSource _dataSource;

  const SupabaseAccountRepository({
    required SupabaseAccountDataSource dataSource,
  }) : _dataSource = dataSource;

  @override
  Future<Result<bool>> isCurrentUserAdmin() async {
    try {
      final isAdmin = await _dataSource.isCurrentUserAdmin();
      return Success<bool>(isAdmin);
    } on Exception catch (error, stackTrace) {
      return Failure<bool>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'is_current_user_admin',
        ),
      );
    }
  }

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
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async {
    final normalizedAccountNumber = targetAccountNumber.trim().toUpperCase();
    if (!_accountNumberPattern.hasMatch(normalizedAccountNumber)) {
      return const Failure<AdminDepositReceipt>(
        ValidationFailure(field: 'accountNumber', code: 'invalid'),
      );
    }

    final amountFailure = _validateRemoteUsdAmount(amount);
    if (amountFailure != null) {
      return Failure<AdminDepositReceipt>(amountFailure);
    }

    final trimmedKey = idempotencyKey.trim();
    if (!_uuidPattern.hasMatch(trimmedKey)) {
      return const Failure<AdminDepositReceipt>(
        ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
      );
    }

    try {
      final receiptRecord = await _dataSource.adminDeposit(
        targetAccountNumber: normalizedAccountNumber,
        amountMinorUnits: amount.minorUnits,
        currencyCode: amount.currencyCode,
        idempotencyKey: trimmedKey,
        description: description,
      );
      return Success<AdminDepositReceipt>(receiptRecord.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<AdminDepositReceipt>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'admin_deposit',
          requestedAmount: amount,
        ),
      );
    }
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) async {
    // Ordinary customer deposits are prohibited in Remote Mode; Admin-only
    // deposits must use the dedicated [adminDeposit] contract.
    return const Failure<BankAccount>(
      UnauthorizedFailure(resource: 'deposit', action: 'admin_required'),
    );
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async {
    final amountFailure = _validateRemoteUsdAmount(amount);
    if (amountFailure != null) {
      return Failure<BankAccount>(amountFailure);
    }

    final trimmedKey = idempotencyKey.trim();
    if (!_uuidPattern.hasMatch(trimmedKey)) {
      return const Failure<BankAccount>(
        ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
      );
    }

    try {
      final resultRecord = await _dataSource.withdrawFunds(
        amountMinorUnits: amount.minorUnits,
        currencyCode: amount.currencyCode,
        idempotencyKey: trimmedKey,
      );
      return Success<BankAccount>(resultRecord.toAccountDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<BankAccount>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'withdraw',
          requestedAmount: amount,
        ),
      );
    }
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async {
    final normalizedRecipient = recipientAccountId.trim().toUpperCase();
    if (!_accountNumberPattern.hasMatch(normalizedRecipient)) {
      return const Failure<TransferReceipt>(
        ValidationFailure(field: 'accountNumber', code: 'invalid'),
      );
    }

    final amountFailure = _validateRemoteUsdAmount(amount);
    if (amountFailure != null) {
      return Failure<TransferReceipt>(amountFailure);
    }

    final trimmedKey = idempotencyKey.trim();
    if (!_uuidPattern.hasMatch(trimmedKey)) {
      return const Failure<TransferReceipt>(
        ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
      );
    }

    try {
      final receiptRecord = await _dataSource.transferFunds(
        recipientAccountNumber: normalizedRecipient,
        amountMinorUnits: amount.minorUnits,
        currencyCode: amount.currencyCode,
        idempotencyKey: trimmedKey,
      );
      return Success<TransferReceipt>(receiptRecord.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<TransferReceipt>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'transfer',
          requestedAmount: amount,
        ),
      );
    }
  }

  static ValidationFailure? _validateRemoteUsdAmount(Money amount) {
    if (!amount.isPositive) {
      return const ValidationFailure(field: 'amount', code: 'non_positive');
    }
    if (amount.currencyCode != 'USD') {
      return const ValidationFailure(field: 'currencyCode', code: 'invalid');
    }
    if (amount.fractionalDigits != 2) {
      return const ValidationFailure(
        field: 'fractionalDigits',
        code: 'mismatch',
      );
    }
    return null;
  }
}
