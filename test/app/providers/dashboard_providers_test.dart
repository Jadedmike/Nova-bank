import 'dart:async';

import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/dashboard_providers.dart';
import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAccountRepository implements AccountRepository {
  int getCurrentAccountCalls = 0;
  int provisionCalls = 0;
  int isAdminCalls = 0;
  FutureOr<Result<bool>> Function()? onIsCurrentUserAdmin;
  FutureOr<Result<BankAccount?>> Function()? onGetCurrentAccount;
  FutureOr<Result<BankAccount>> Function(String currencyCode)? onProvision;

  @override
  Future<Result<bool>> isCurrentUserAdmin() async {
    isAdminCalls += 1;
    return onIsCurrentUserAdmin != null
        ? await onIsCurrentUserAdmin!()
        : const Success<bool>(false);
  }

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async => const Failure<AdminDepositReceipt>(UnexpectedFailure());

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    getCurrentAccountCalls += 1;
    return onGetCurrentAccount != null
        ? await onGetCurrentAccount!()
        : const Success<BankAccount?>(null);
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    provisionCalls += 1;
    return onProvision != null
        ? await onProvision!(currencyCode)
        : const Failure<BankAccount>(UnexpectedFailure());
  }

  @override
  Future<Result<List<BankAccount>>> getAccounts() async =>
      const Success<List<BankAccount>>(<BankAccount>[]);

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async => const Failure<BankAccount>(NotFoundFailure(resource: 'account'));

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<BankAccount>(UnexpectedFailure());

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<BankAccount>(UnexpectedFailure());

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<TransferReceipt>(UnexpectedFailure());
}

class _FakeTransactionRepository implements TransactionRepository {
  final List<({String accountId, int limit, TransactionCursor? cursor})>
  pageCalls = <({String accountId, int limit, TransactionCursor? cursor})>[];

  Future<Result<TransactionPage>> Function(
    String accountId,
    int limit,
    TransactionCursor? cursor,
  )?
  onGetPage;

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    pageCalls.add((accountId: accountId, limit: limit, cursor: cursor));
    if (onGetPage != null) {
      return onGetPage!(accountId, limit, cursor);
    }
    return Success<TransactionPage>(
      TransactionPage(items: const <BankTransaction>[], hasMore: false),
    );
  }

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async => const Success<List<BankTransaction>>(<BankTransaction>[]);
}

BankAccount _account({
  String id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  String ownerUserId = '11111111-1111-4111-8111-111111111111',
  String accountNumber = 'NB-100001',
  int minorUnits = 125000,
  BankAccountStatus status = BankAccountStatus.active,
}) {
  return BankAccount(
    id: id,
    ownerUserId: ownerUserId,
    accountNumber: accountNumber,
    balance: Money.fromMinorUnits(minorUnits, currencyCode: 'USD'),
    status: status,
  );
}

BankTransaction _tx({
  required String id,
  required String accountId,
  required DateTime createdAt,
  int minorUnits = 1000,
  BankTransactionType type = BankTransactionType.deposit,
}) {
  return BankTransaction(
    id: id,
    accountId: accountId,
    type: type,
    amount: Money.fromMinorUnits(minorUnits, currencyCode: 'USD'),
    createdAt: createdAt,
    description: 'Tx $id',
  );
}

Future<void> _flushMicrotasks() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('dashboard_providers', () {
    test(
      'Remote mode loads account and paginated transactions without touching mockBankingApiProvider',
      () async {
        final account = _account();
        final tx1 = _tx(
          id: '44444444-4444-4444-8444-444444444444',
          accountId: account.id,
          createdAt: DateTime.utc(2026, 11, 25, 10, 2),
          minorUnits: 5000,
        );
        final fakeAccountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(account);
        final fakeTxRepo = _FakeTransactionRepository()
          ..onGetPage = (accountId, limit, cursor) async {
            return Success<TransactionPage>(
              TransactionPage(items: <BankTransaction>[tx1], hasMore: false),
            );
          };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            mockBankingApiProvider.overrideWith(
              (ref) => throw StateError('Remote mode must never touch Mock'),
            ),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        expect(container.read(accountDashboardProvider).isLoading, isTrue);

        await _flushMicrotasks();

        final accountState = container.read(accountDashboardProvider);
        expect(accountState.isLoading, isFalse);
        expect(accountState.account, equals(account));
        expect(accountState.hasNoAccount, isFalse);
        expect(accountState.failure, isNull);

        final txState = container.read(transactionHistoryProvider);
        expect(txState.isInitialLoading, isFalse);
        expect(txState.accountId, account.id);
        expect(txState.items, equals(<BankTransaction>[tx1]));
        expect(txState.hasMore, isFalse);
        expect(fakeTxRepo.pageCalls, hasLength(1));
        expect(fakeTxRepo.pageCalls.single.accountId, account.id);
        expect(
          fakeTxRepo.pageCalls.single.limit,
          TransactionRepository.defaultPageLimit,
        );
      },
    );

    test(
      'empty account state supports explicit provisionPrimaryAccount and loads transactions for provisioned account',
      () async {
        final provisioned = _account(accountNumber: 'NB-200002', minorUnits: 0);
        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onGetCurrentAccount = () =>
            const Success<BankAccount?>(null);
        fakeAccountRepo.onProvision = (_) => Success<BankAccount>(provisioned);
        final fakeTxRepo = _FakeTransactionRepository();

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        await _flushMicrotasks();

        final emptyState = container.read(accountDashboardProvider);
        expect(emptyState.hasNoAccount, isTrue);
        expect(emptyState.account, isNull);
        expect(emptyState.failure, isNull);
        expect(fakeTxRepo.pageCalls, isEmpty);

        await container
            .read(accountDashboardProvider.notifier)
            .provisionPrimaryAccount();
        await _flushMicrotasks();

        expect(fakeAccountRepo.provisionCalls, 1);
        expect(container.read(accountDashboardProvider).account, provisioned);
        expect(container.read(accountDashboardProvider).hasNoAccount, isFalse);
        expect(fakeTxRepo.pageCalls, hasLength(1));
        expect(fakeTxRepo.pageCalls.single.accountId, provisioned.id);
      },
    );

    test(
      'propagates account failures without falling back to empty state or mock',
      () async {
        final fakeAccountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () =>
              const Failure<BankAccount?>(NetworkFailure());
        final fakeTxRepo = _FakeTransactionRepository();

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);

        await _flushMicrotasks();

        final state = container.read(accountDashboardProvider);
        expect(state.isLoading, isFalse);
        expect(state.hasNoAccount, isFalse);
        expect(state.account, isNull);
        expect(state.failure, isA<NetworkFailure>());
        expect(fakeTxRepo.pageCalls, isEmpty);
      },
    );

    test(
      'paginates with cursor, deduplicates overlapping IDs, prevents concurrent page loads, and retains items on pagination error',
      () async {
        final account = _account();
        final t3 = DateTime.utc(2026, 11, 25, 10, 3);
        final t2 = DateTime.utc(2026, 11, 25, 10, 2);
        final t1 = DateTime.utc(2026, 11, 25, 10, 1);

        final tx3 = _tx(
          id: '33333333-3333-4333-8333-333333333333',
          accountId: account.id,
          createdAt: t3,
        );
        final tx2 = _tx(
          id: '22222222-2222-4222-8222-222222222222',
          accountId: account.id,
          createdAt: t2,
        );
        final tx1 = _tx(
          id: '11111111-1111-4111-8111-111111111111',
          accountId: account.id,
          createdAt: t1,
        );
        final cursor1 = TransactionCursor(createdAt: t2, id: tx2.id);

        final page2Completer = Completer<Result<TransactionPage>>();
        var page2Attempts = 0;

        final fakeAccountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(account);
        final fakeTxRepo = _FakeTransactionRepository()
          ..onGetPage = (accountId, limit, cursor) async {
            if (cursor == null) {
              return Success<TransactionPage>(
                TransactionPage(
                  items: <BankTransaction>[tx3, tx2],
                  nextCursor: cursor1,
                  hasMore: true,
                ),
              );
            }
            page2Attempts += 1;
            if (page2Attempts == 1) {
              return page2Completer.future;
            }
            // Retry returns a duplicate tx2 plus new tx1 to verify deduplication.
            return Success<TransactionPage>(
              TransactionPage(
                items: <BankTransaction>[tx2, tx1],
                nextCursor: null,
                hasMore: false,
              ),
            );
          };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        await _flushMicrotasks();

        expect(
          container.read(transactionHistoryProvider).items.map((t) => t.id),
          equals(<String>[tx3.id, tx2.id]),
        );
        expect(container.read(transactionHistoryProvider).hasMore, isTrue);

        // Trigger overlapping loadNextPage calls; only one request must fire.
        final notifier = container.read(transactionHistoryProvider.notifier);
        final f1 = notifier.loadNextPage();
        final f2 = notifier.loadNextPage();
        expect(page2Attempts, 1);
        expect(
          container.read(transactionHistoryProvider).isLoadingMore,
          isTrue,
        );

        // Fail first page-2 attempt: previously loaded items and cursor must remain intact.
        page2Completer.complete(
          const Failure<TransactionPage>(NetworkFailure()),
        );
        await Future.wait<void>(<Future<void>>[f1, f2]);

        final afterFail = container.read(transactionHistoryProvider);
        expect(afterFail.isLoadingMore, isFalse);
        expect(afterFail.paginationFailure, isA<NetworkFailure>());
        expect(
          afterFail.items.map((t) => t.id),
          equals(<String>[tx3.id, tx2.id]),
        );
        expect(afterFail.hasMore, isTrue);
        expect(afterFail.nextCursor, equals(cursor1));

        // Retry page 2: succeeds, deduplicates tx2, appends tx1, clears error.
        await notifier.loadNextPage();

        final afterRetry = container.read(transactionHistoryProvider);
        expect(afterRetry.paginationFailure, isNull);
        expect(afterRetry.hasMore, isFalse);
        expect(afterRetry.nextCursor, isNull);
        expect(
          afterRetry.items.map((t) => t.id),
          equals(<String>[tx3.id, tx2.id, tx1.id]),
        );
      },
    );

    test(
      'bumping authSessionEpochProvider invalidates account and transaction state for new user without data leakage',
      () async {
        final userAAccount = _account(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: '11111111-1111-4111-8111-111111111111',
          accountNumber: 'NB-100001',
        );
        final userBAccount = _account(
          id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          ownerUserId: '22222222-2222-4222-8222-222222222222',
          accountNumber: 'NB-200002',
        );

        var activeAccount = userAAccount;
        final fakeAccountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(activeAccount);
        final fakeTxRepo = _FakeTransactionRepository()
          ..onGetPage = (accountId, limit, cursor) async {
            return Success<TransactionPage>(
              TransactionPage(
                items: <BankTransaction>[
                  _tx(
                    id: accountId == userAAccount.id
                        ? '10000000-0000-4000-8000-000000000001'
                        : '20000000-0000-4000-8000-000000000002',
                    accountId: accountId,
                    createdAt: DateTime.utc(2026, 11, 25, 10, 0),
                  ),
                ],
                hasMore: false,
              ),
            );
          };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        await _flushMicrotasks();
        expect(
          container.read(accountDashboardProvider).account?.accountNumber,
          'NB-100001',
        );
        expect(
          container.read(transactionHistoryProvider).items.single.accountId,
          userAAccount.id,
        );

        // Switch user and bump auth session epoch.
        activeAccount = userBAccount;
        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();

        expect(
          container.read(accountDashboardProvider).account?.accountNumber,
          'NB-200002',
        );
        expect(
          container.read(transactionHistoryProvider).items.single.accountId,
          userBAccount.id,
        );
      },
    );

    test(
      'L-1: loadNextPage is blocked during an in-flight silent first-page refresh and cannot append stale cursor items',
      () async {
        final account = _account();
        final t3 = DateTime.utc(2026, 11, 25, 10, 3);
        final t2 = DateTime.utc(2026, 11, 25, 10, 2);
        final t1 = DateTime.utc(2026, 11, 25, 10, 1);

        final tx3 = _tx(
          id: '33333333-3333-4333-8333-333333333333',
          accountId: account.id,
          createdAt: t3,
        );
        final tx2 = _tx(
          id: '22222222-2222-4222-8222-222222222222',
          accountId: account.id,
          createdAt: t2,
        );
        final tx1 = _tx(
          id: '11111111-1111-4111-8111-111111111111',
          accountId: account.id,
          createdAt: t1,
        );
        final cursor1 = TransactionCursor(createdAt: t2, id: tx2.id);

        final refreshCompleter = Completer<Result<TransactionPage>>();
        var firstPageCalls = 0;

        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onGetCurrentAccount = () =>
            Success<BankAccount?>(account);
        final fakeTxRepo = _FakeTransactionRepository();
        fakeTxRepo.onGetPage = (accountId, limit, cursor) async {
          if (cursor == null) {
            firstPageCalls += 1;
            if (firstPageCalls == 1) {
              return Success<TransactionPage>(
                TransactionPage(
                  items: <BankTransaction>[tx2],
                  nextCursor: cursor1,
                  hasMore: true,
                ),
              );
            }
            return refreshCompleter.future;
          }
          return Success<TransactionPage>(
            TransactionPage(
              items: <BankTransaction>[tx1],
              nextCursor: null,
              hasMore: false,
            ),
          );
        };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        await _flushMicrotasks();
        expect(
          container.read(transactionHistoryProvider).items.map((t) => t.id),
          equals(<String>[tx2.id]),
        );

        // Start silent refresh (isInitialLoading remains false) and attempt loadNextPage while in flight.
        final notifier = container.read(transactionHistoryProvider.notifier);
        final refreshFuture = notifier.refresh(showLoadingSpinner: false);
        expect(
          container.read(transactionHistoryProvider).isInitialLoading,
          isFalse,
        );

        await notifier.loadNextPage();
        expect(
          fakeTxRepo.pageCalls.where((call) => call.cursor != null),
          isEmpty,
        );

        // Complete silent refresh with fresh page 1; no stale page-2 items may appear.
        refreshCompleter.complete(
          Success<TransactionPage>(
            TransactionPage(
              items: <BankTransaction>[tx3, tx2],
              nextCursor: cursor1,
              hasMore: true,
            ),
          ),
        );
        await refreshFuture;

        final state = container.read(transactionHistoryProvider);
        expect(state.items.map((t) => t.id), equals(<String>[tx3.id, tx2.id]));
        expect(state.isLoadingMore, isFalse);
      },
    );

    test(
      'M-2.A: stale account response completing after clear() or epoch bump cannot restore old user account',
      () async {
        final staleAccount = _account(accountNumber: 'NB-OLD001');
        final staleCompleter = Completer<Result<BankAccount?>>();

        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onGetCurrentAccount = () => staleCompleter.future;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        await _flushMicrotasks();
        expect(fakeAccountRepo.getCurrentAccountCalls, 1);

        // Explicitly clear state while request is still pending.
        container.read(accountDashboardProvider.notifier).clear();
        expect(container.read(accountDashboardProvider).account, isNull);
        expect(container.read(accountDashboardProvider).isLoading, isFalse);

        // Complete stale response after clear: must be discarded without refetch.
        staleCompleter.complete(Success<BankAccount?>(staleAccount));
        await _flushMicrotasks();

        expect(container.read(accountDashboardProvider).account, isNull);
        expect(container.read(accountDashboardProvider).hasNoAccount, isFalse);
        expect(container.read(accountDashboardProvider).failure, isNull);
        expect(fakeAccountRepo.getCurrentAccountCalls, 1);
      },
    );

    test(
      'M-2.B: stale transaction response completing after clear() cannot restore old transactions',
      () async {
        final account = _account();
        final staleTx = _tx(
          id: '99999999-9999-4999-8999-999999999999',
          accountId: account.id,
          createdAt: DateTime.utc(2026, 11, 25, 10, 0),
        );
        final staleTxCompleter = Completer<Result<TransactionPage>>();

        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onGetCurrentAccount = () =>
            Success<BankAccount?>(account);
        final fakeTxRepo = _FakeTransactionRepository();
        fakeTxRepo.onGetPage = (accountId, limit, cursor) =>
            staleTxCompleter.future;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
            transactionRepositoryProvider.overrideWithValue(fakeTxRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
          fireImmediately: true,
        );
        final txSub = container.listen(
          transactionHistoryProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);

        await _flushMicrotasks();
        expect(fakeTxRepo.pageCalls, hasLength(1));

        // Explicitly clear both notifiers while transaction fetch is pending.
        container.read(transactionHistoryProvider.notifier).clear();
        container.read(accountDashboardProvider.notifier).clear();

        staleTxCompleter.complete(
          Success<TransactionPage>(
            TransactionPage(
              items: <BankTransaction>[staleTx],
              nextCursor: null,
              hasMore: false,
            ),
          ),
        );
        await _flushMicrotasks();

        final txState = container.read(transactionHistoryProvider);
        expect(txState.items, isEmpty);
        expect(txState.accountId, isNull);
        expect(txState.nextCursor, isNull);
        expect(txState.hasMore, isFalse);
        expect(txState.initialFailure, isNull);
        expect(txState.paginationFailure, isNull);
        expect(fakeTxRepo.pageCalls, hasLength(1));
      },
    );

    test(
      'adminCapabilityProvider resolves server-derived admin flag in Remote Mode, fails closed on error, clears on clear(), and skips RPC in Mock Mode',
      () async {
        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onIsCurrentUserAdmin = () => const Success<bool>(true);

        final remoteContainer = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
          ],
        );
        addTearDown(remoteContainer.dispose);

        final sub = remoteContainer.listen(
          adminCapabilityProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        await _flushMicrotasks();
        expect(remoteContainer.read(adminCapabilityProvider).isAdmin, isTrue);
        expect(fakeAccountRepo.isAdminCalls, 1);

        remoteContainer.read(adminCapabilityProvider.notifier).clear();
        expect(remoteContainer.read(adminCapabilityProvider).isAdmin, isFalse);

        // Error fails closed (isAdmin == false)
        fakeAccountRepo.onIsCurrentUserAdmin = () =>
            const Failure<bool>(NetworkFailure());
        remoteContainer.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();
        expect(remoteContainer.read(adminCapabilityProvider).isAdmin, isFalse);
        expect(
          remoteContainer.read(adminCapabilityProvider).failure,
          isA<NetworkFailure>(),
        );

        // Mock mode skips RPC completely
        final mockRepo = _FakeAccountRepository();
        final mockContainer = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.mock),
            accountRepositoryProvider.overrideWithValue(mockRepo),
          ],
        );
        addTearDown(mockContainer.dispose);
        expect(mockContainer.read(adminCapabilityProvider).isAdmin, isFalse);
        expect(mockRepo.isAdminCalls, 0);
      },
    );

    test(
      'L-2: stale AdminCapabilityNotifier response completing after clear() or authSessionEpoch bump cannot restore isAdmin',
      () async {
        final staleAdminCompleter = Completer<Result<bool>>();
        final nextUserCompleter = Completer<Result<bool>>();
        var calls = 0;

        final fakeAccountRepo = _FakeAccountRepository();
        fakeAccountRepo.onIsCurrentUserAdmin = () {
          calls += 1;
          if (calls == 1) {
            return staleAdminCompleter.future;
          }
          return nextUserCompleter.future;
        };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(fakeAccountRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(
          adminCapabilityProvider,
          (_, _) {},
          fireImmediately: true,
        );
        addTearDown(sub.close);

        await _flushMicrotasks();
        expect(calls, 1);
        expect(container.read(adminCapabilityProvider).isLoading, isTrue);

        // Explicit clear() while request is pending must fail closed and discard late Success(true).
        container.read(adminCapabilityProvider.notifier).clear();
        expect(container.read(adminCapabilityProvider).isAdmin, isFalse);
        expect(container.read(adminCapabilityProvider).isLoading, isFalse);

        staleAdminCompleter.complete(const Success<bool>(true));
        await _flushMicrotasks();

        expect(container.read(adminCapabilityProvider).isAdmin, isFalse);
        expect(container.read(adminCapabilityProvider).failure, isNull);
        expect(calls, 1);

        // Now simulate a session epoch bump (e.g. admin logs out, customer logs in):
        // start a new in-flight check, bump again before it completes, and verify stale
        // Success(true) from the previous epoch cannot leak into the new session.
        final secondEpochCompleter = Completer<Result<bool>>();
        fakeAccountRepo.onIsCurrentUserAdmin = () {
          calls += 1;
          if (calls == 2) {
            return nextUserCompleter.future;
          }
          return secondEpochCompleter.future;
        };

        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();
        expect(calls, 2);

        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();
        expect(calls, 3);

        // Resolve new session as non-admin first, then resolve stale previous-epoch call as admin.
        secondEpochCompleter.complete(const Success<bool>(false));
        await _flushMicrotasks();
        expect(container.read(adminCapabilityProvider).isAdmin, isFalse);

        nextUserCompleter.complete(const Success<bool>(true));
        await _flushMicrotasks();
        expect(container.read(adminCapabilityProvider).isAdmin, isFalse);
      },
    );
  });
}
