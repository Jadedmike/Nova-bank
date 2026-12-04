import '../../errors/result.dart';
import '../entities/admin_deposit_receipt.dart';
import '../entities/bank_account.dart';
import '../entities/transfer_receipt.dart';
import '../money.dart';

/// Domain contract for bank account queries, provisioning, and
/// balance-mutating operations.
///
/// Implementations are responsible for enforcing positive amounts, ownership
/// under the active authenticated session, sufficient funds, recipient
/// verification, and atomic balance + transaction persistence.
abstract interface class AccountRepository {
  /// Returns whether the currently authenticated user holds the trusted
  /// server-derived Admin role.
  Future<Result<bool>> isCurrentUserAdmin();

  /// Returns all [BankAccount] records owned by the currently authenticated
  /// user, or an empty list when the user has not provisioned an account yet.
  Future<Result<List<BankAccount>>> getAccounts();

  /// Returns the [BankAccount] matching [accountId] owned by the currently
  /// authenticated user, or [NotFoundFailure] if absent or inaccessible.
  Future<Result<BankAccount>> getAccountById({required String accountId});

  /// Idempotently provisions a zero-balance primary [BankAccount] in
  /// [currencyCode] for the currently authenticated user, returning the
  /// existing primary account if one already exists.
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  });

  /// Returns the primary [BankAccount] owned by the currently authenticated
  /// user, or `null` if unavailable.
  Future<Result<BankAccount?>> getCurrentAccount();

  /// Executes an Admin-only deposit into the active account identified by
  /// public [targetAccountNumber] (`NB-...`) using [idempotencyKey].
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  });

  /// Deposits a positive [amount] into the active user's account using
  /// [idempotencyKey] to prevent duplicate mutations on retries (Mock Mode).
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  });

  /// Withdraws a positive [amount] from the active user's account when funds
  /// are sufficient, using [idempotencyKey] to prevent duplicate mutations.
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  });

  /// Atomically transfers a positive [amount] from the active user's account
  /// to [recipientAccountId], updating both accounts and ledger entries with
  /// [idempotencyKey] deduplication.
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  });
}
