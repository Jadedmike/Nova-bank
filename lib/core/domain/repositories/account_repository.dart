import '../../errors/result.dart';
import '../entities/bank_account.dart';
import '../entities/transfer_receipt.dart';
import '../money.dart';

/// Domain contract for bank account queries and balance-mutating operations.
///
/// Implementations are responsible for enforcing positive amounts, ownership
/// under the active authenticated session, sufficient funds, recipient
/// verification, and atomic balance + transaction persistence.
abstract interface class AccountRepository {
  /// Returns the primary [BankAccount] owned by the currently authenticated
  /// user, or `null` if unavailable.
  Future<Result<BankAccount?>> getCurrentAccount();

  /// Deposits a positive [amount] into the active user's account using
  /// [idempotencyKey] to prevent duplicate mutations on retries.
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
