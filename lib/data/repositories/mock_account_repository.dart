import '../../core/domain/entities/admin_deposit_receipt.dart';
import '../../core/domain/entities/bank_account.dart';
import '../../core/domain/entities/transfer_receipt.dart';
import '../../core/domain/money.dart';
import '../../core/domain/repositories/account_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../mock_backend/mock_banking_api.dart';

/// Concrete [AccountRepository] backed by [MockBankingApi].
///
/// Delegates account lookup, provisioning, deposits, withdrawals, and
/// double-entry transfers directly to [MockBankingApi] without duplicating
/// validation, currency checks, session authentication, ownership verification,
/// balance arithmetic, or storage access. Application startup remains
/// responsible for awaiting [MockBankingApi.initialize] before invoking
/// repository operations.
class MockAccountRepository implements AccountRepository {
  final MockBankingApi _api;

  /// Creates a [MockAccountRepository] delegating all operations to [api].
  const MockAccountRepository({required MockBankingApi api}) : _api = api;

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async {
    return const Failure<AdminDepositReceipt>(
      UnauthorizedFailure(resource: 'deposit', action: 'admin_required'),
    );
  }

  @override
  Future<Result<List<BankAccount>>> getAccounts() {
    return _api.getAccounts();
  }

  @override
  Future<Result<BankAccount>> getAccountById({required String accountId}) {
    return _api.getAccountById(accountId: accountId);
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) {
    return _api.provisionPrimaryAccount(currencyCode: currencyCode);
  }

  @override
  Future<Result<BankAccount?>> getCurrentAccount() {
    return _api.getCurrentAccount();
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) {
    return _api.deposit(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) {
    return _api.withdraw(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) {
    return _api.transfer(
      recipientAccountId: recipientAccountId,
      amount: amount,
      idempotencyKey: idempotencyKey,
    );
  }
}
