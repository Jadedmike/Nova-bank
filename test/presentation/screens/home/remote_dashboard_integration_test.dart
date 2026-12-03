import 'dart:async';

import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/dashboard_providers.dart';
import 'package:bank_systm/app/router/app_router.dart';
import 'package:bank_systm/app/router/app_routes.dart';
import 'package:bank_systm/app/router/auth_navigation_notifier.dart';
import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/auth_repository.dart';
import 'package:bank_systm/core/domain/repositories/card_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/home/activity_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/utils/banking_failure_message_mapper.dart';
import 'package:bank_systm/presentation/utils/clipboard_helper.dart';
import 'package:bank_systm/presentation/widgets/action_tile_button.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _RemoteStubCardRepository implements CardRepository {
  @override
  Future<Result<List<VirtualCard>>> getCards() async =>
      const Success<List<VirtualCard>>(<VirtualCard>[]);

  @override
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}

class _RemoteStubAuthRepository implements AuthRepository {
  int logoutCalls = 0;

  @override
  Future<Result<void>> logout() async {
    logoutCalls += 1;
    return Result.voidSuccess;
  }

  @override
  Future<Result<User?>> getCurrentUser() async => const Success<User?>(null);

  @override
  Future<Result<bool>> hasRegisteredUsers() async => const Success<bool>(true);

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) async => const Failure<User>(UnauthenticatedFailure());

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) async => const Failure<RegistrationResult>(UnexpectedFailure());
}

class _RemoteStubAccountRepository implements AccountRepository {
  int getCurrentAccountCalls = 0;
  int provisionCalls = 0;
  int mutationCalls = 0;
  int adminDepositCalls = 0;
  final List<String> capturedIdempotencyKeys = <String>[];
  String? lastAdminTargetAccount;

  bool isAdmin = false;
  Future<Result<BankAccount?>> Function()? onGetCurrentAccount;
  Future<Result<BankAccount>> Function(String currencyCode)? onProvision;
  Future<Result<AdminDepositReceipt>> Function(
    String targetAccountNumber,
    Money amount,
    String idempotencyKey,
  )?
  onAdminDeposit;
  Future<Result<BankAccount>> Function(Money amount, String idempotencyKey)?
  onWithdraw;
  Future<Result<TransferReceipt>> Function(
    String recipientAccountNumber,
    Money amount,
    String idempotencyKey,
  )?
  onTransfer;

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => Success<bool>(isAdmin);

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async {
    adminDepositCalls += 1;
    lastAdminTargetAccount = targetAccountNumber;
    capturedIdempotencyKeys.add(idempotencyKey);
    if (onAdminDeposit != null) {
      return onAdminDeposit!(targetAccountNumber, amount, idempotencyKey);
    }
    return const Failure<AdminDepositReceipt>(
      UnauthorizedFailure(resource: 'admin_deposit', action: 'admin_required'),
    );
  }

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    getCurrentAccountCalls += 1;
    return onGetCurrentAccount != null
        ? onGetCurrentAccount!()
        : const Success<BankAccount?>(null);
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    provisionCalls += 1;
    return onProvision != null
        ? onProvision!(currencyCode)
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
  }) async {
    mutationCalls += 1;
    return const Failure<BankAccount>(
      UnauthorizedFailure(resource: 'deposit', action: 'admin_required'),
    );
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async {
    mutationCalls += 1;
    capturedIdempotencyKeys.add(idempotencyKey);
    if (onWithdraw != null) {
      return onWithdraw!(amount, idempotencyKey);
    }
    return const Failure<BankAccount>(UnexpectedFailure());
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async {
    mutationCalls += 1;
    capturedIdempotencyKeys.add(idempotencyKey);
    if (onTransfer != null) {
      return onTransfer!(recipientAccountId, amount, idempotencyKey);
    }
    return const Failure<TransferReceipt>(UnexpectedFailure());
  }
}

class _RemoteStubTransactionRepository implements TransactionRepository {
  final List<({String accountId, TransactionCursor? cursor})> calls =
      <({String accountId, TransactionCursor? cursor})>[];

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
    calls.add((accountId: accountId, cursor: cursor));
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

BankAccount _remoteAccount({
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

BankTransaction _remoteTx({
  required String id,
  required String accountId,
  required DateTime createdAt,
  int minorUnits = 2500,
  BankTransactionType type = BankTransactionType.deposit,
  String? description,
}) {
  return BankTransaction(
    id: id,
    accountId: accountId,
    type: type,
    amount: Money.fromMinorUnits(minorUnits, currencyCode: 'USD'),
    createdAt: createdAt,
    description: description,
  );
}

Widget _buildRemoteDashboard({
  required AccountRepository accountRepo,
  required TransactionRepository txRepo,
}) {
  return ProviderScope(
    overrides: [
      backendModeProvider.overrideWithValue(BackendMode.remote),
      remoteAuthSessionEventsProvider.overrideWithValue(null),
      mockBankingApiProvider.overrideWith(
        (ref) => throw StateError('Remote UI must never touch MockBankingApi'),
      ),
      accountRepositoryProvider.overrideWithValue(accountRepo),
      transactionRepositoryProvider.overrideWithValue(txRepo),
      cardRepositoryProvider.overrideWithValue(_RemoteStubCardRepository()),
      initialAuthNavigationStatusProvider.overrideWithValue(
        AuthNavigationStatus.authenticated,
      ),
      appRouterInitialLocationProvider.overrideWithValue(
        AppRoutes.dashboardPath,
      ),
    ],
    child: const NovaBankApp(),
  );
}

void main() {
  group('Remote Dashboard Account UI Integration', () {
    testWidgets(
      'shows loading, then displays remote accountNumber, balance, currency, status, and disables financial mutations in Remote Mode',
      (tester) async {
        final completer = Completer<Result<BankAccount?>>();
        final account = _remoteAccount(
          accountNumber: 'NB-778899',
          minorUnits: 345600,
          status: BankAccountStatus.frozen,
        );
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () => completer.future;
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pump();

        expect(find.text('Loading...'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        completer.complete(Success<BankAccount?>(account));
        await tester.pumpAndSettle();

        expect(find.text('USD 3456.00'), findsOneWidget);
        expect(find.text('Account ID: NB-778899'), findsOneWidget);
        expect(find.text('Frozen'), findsOneWidget);
        expect(
          find.text(
            'Deposits in Remote Mode are restricted to administrators.',
          ),
          findsOneWidget,
        );

        // Verify all 3 financial action tiles are disabled in Remote Mode.
        final actionTiles = tester
            .widgetList<ActionTileButton>(find.byType(ActionTileButton))
            .toList();
        expect(actionTiles, hasLength(3));
        for (final tile in actionTiles) {
          expect(tile.onTap, isNull);
        }

        // Tapping disabled Deposit/Withdraw/Transfer never opens dialogs or mutates.
        await tester.tap(find.text('Deposit'));
        await tester.tap(find.text('Withdraw'));
        await tester.tap(find.text('Transfer'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(accountRepo.mutationCalls, 0);

        // Account tab shows accountNumber, status, ownerUserId, currency, balance.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(find.text('NB-778899'), findsOneWidget);
        expect(find.text('Frozen'), findsOneWidget);
        expect(find.text(account.ownerUserId), findsOneWidget);
        expect(find.text('USD'), findsOneWidget);
        expect(find.text('USD 3456.00'), findsOneWidget);
      },
    );

    testWidgets(
      'renders empty account state with explicit Create Primary Account button and loads account after provisioning',
      (tester) async {
        final provisioned = _remoteAccount(
          accountNumber: 'NB-550001',
          minorUnits: 0,
        );
        final accountRepo = _RemoteStubAccountRepository();
        accountRepo.onGetCurrentAccount = () async =>
            const Success<BankAccount?>(null);
        accountRepo.onProvision = (_) async =>
            Success<BankAccount>(provisioned);
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        expect(find.text('No bank account found yet.'), findsOneWidget);
        expect(find.text('Create Primary Account'), findsOneWidget);
        expect(accountRepo.provisionCalls, 0);

        await tester.tap(find.text('Create Primary Account'));
        await tester.pumpAndSettle();

        expect(accountRepo.provisionCalls, 1);
        expect(find.text('USD 0.00'), findsOneWidget);
        expect(find.text('Account ID: NB-550001'), findsOneWidget);
        expect(txRepo.calls, hasLength(1));
        expect(txRepo.calls.single.accountId, provisioned.id);
      },
    );

    testWidgets(
      'renders account failure state with Retry button and recovers on retry',
      (tester) async {
        final account = _remoteAccount(accountNumber: 'NB-400001');
        var attempt = 0;
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async {
            attempt += 1;
            if (attempt == 1) {
              return const Failure<BankAccount?>(NetworkFailure());
            }
            return Success<BankAccount?>(account);
          };
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(BankingFailureMessageMapper.networkErrorMessage),
          findsOneWidget,
        );
        expect(find.text('No bank account found yet.'), findsNothing);
        expect(find.text('Retry'), findsOneWidget);

        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(attempt, 2);
        expect(find.text('Account ID: NB-400001'), findsOneWidget);
      },
    );

    testWidgets(
      'redirects to LoginScreen on UnauthenticatedFailure during account load',
      (tester) async {
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => const Failure<BankAccount?>(
            UnauthenticatedFailure(code: 'session_expired'),
          );
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );
  });

  group('Remote Activity Transaction Pagination UI Integration', () {
    testWidgets(
      'paginates via Load More, prevents duplicates, retains loaded items on page-2 failure, and recovers on retry',
      (tester) async {
        final account = _remoteAccount();
        final t2 = DateTime.utc(2026, 11, 25, 10, 2);
        final t1 = DateTime.utc(2026, 11, 25, 10, 1);

        final tx2 = _remoteTx(
          id: '22222222-2222-4222-8222-222222222222',
          accountId: account.id,
          createdAt: t2,
          minorUnits: 5000,
          description: 'Page 1 deposit',
        );
        final tx1 = _remoteTx(
          id: '11111111-1111-4111-8111-111111111111',
          accountId: account.id,
          createdAt: t1,
          minorUnits: 1500,
          type: BankTransactionType.withdrawal,
          description: 'Page 2 withdrawal',
        );
        final cursor = TransactionCursor(createdAt: t2, id: tx2.id);

        var page2Calls = 0;
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository()
          ..onGetPage = (accountId, limit, reqCursor) async {
            if (reqCursor == null) {
              return Success<TransactionPage>(
                TransactionPage(
                  items: <BankTransaction>[tx2],
                  nextCursor: cursor,
                  hasMore: true,
                ),
              );
            }
            page2Calls += 1;
            if (page2Calls == 1) {
              return const Failure<TransactionPage>(NetworkFailure());
            }
            return Success<TransactionPage>(
              TransactionPage(
                items: <BankTransaction>[tx2, tx1],
                nextCursor: null,
                hasMore: false,
              ),
            );
          };

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        // Switch to Activity tab.
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();

        expect(find.text('+USD 50.00'), findsOneWidget);
        expect(find.text('Load More'), findsOneWidget);

        // First page-2 attempt fails: page-1 item stays visible and inline Retry appears.
        await tester.tap(find.text('Load More'));
        await tester.pumpAndSettle();

        expect(find.text('+USD 50.00'), findsOneWidget);
        expect(
          find.text(BankingFailureMessageMapper.networkErrorMessage),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);

        // Retry page 2: succeeds, deduplicates tx2, appends tx1, removes Load More.
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.text('+USD 50.00'), findsOneWidget);
        expect(find.text('-USD 15.00'), findsOneWidget);
        expect(find.text('Load More'), findsNothing);
        expect(
          txRepo.calls.every((call) => call.accountId == account.id),
          isTrue,
        );
      },
    );

    testWidgets(
      'Activity tab shows error with Retry on initial transaction failure instead of empty state',
      (tester) async {
        final account = _remoteAccount();
        var attempt = 0;
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository()
          ..onGetPage = (accountId, limit, cursor) async {
            attempt += 1;
            if (attempt == 1) {
              return const Failure<TransactionPage>(UnauthorizedFailure());
            }
            return Success<TransactionPage>(
              TransactionPage(items: const <BankTransaction>[], hasMore: false),
            );
          };

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(ActivityTabView),
            matching: find.text('Unauthorized operation'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(ActivityTabView),
            matching: find.text('No transactions yet'),
          ),
          findsNothing,
        );
        final retryButton = find.descendant(
          of: find.byType(ActivityTabView),
          matching: find.text('Retry'),
        );
        expect(retryButton, findsOneWidget);

        await tester.tap(retryButton);
        await tester.pumpAndSettle();

        expect(attempt, 2);
        expect(
          find.descendant(
            of: find.byType(ActivityTabView),
            matching: find.text('No transactions yet'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'M-2.C: logout explicitly clears account and transaction provider state before navigation without refetching',
      (tester) async {
        final account = _remoteAccount(accountNumber: 'NB-880001');
        final tx = _remoteTx(
          id: '10000000-0000-4000-8000-000000000001',
          accountId: account.id,
          createdAt: DateTime.utc(2026, 11, 25, 10, 0),
        );
        final authRepo = _RemoteStubAuthRepository();
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository()
          ..onGetPage = (accountId, limit, cursor) async =>
              Success<TransactionPage>(
                TransactionPage(
                  items: <BankTransaction>[tx],
                  nextCursor: null,
                  hasMore: false,
                ),
              );

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            remoteAuthSessionEventsProvider.overrideWithValue(null),
            authRepositoryProvider.overrideWithValue(authRepo),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            transactionRepositoryProvider.overrideWithValue(txRepo),
            cardRepositoryProvider.overrideWithValue(
              _RemoteStubCardRepository(),
            ),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.authenticated,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              AppRoutes.dashboardPath,
            ),
          ],
        );
        addTearDown(container.dispose);

        // Hold external subscriptions so autoDispose alone cannot hide missing clear().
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

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(container.read(accountDashboardProvider).account, account);
        expect(container.read(transactionHistoryProvider).items, hasLength(1));

        await tester.tap(find.byIcon(Icons.logout).first);
        await tester.pumpAndSettle();

        expect(authRepo.logoutCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(container.read(accountDashboardProvider).account, isNull);
        expect(container.read(accountDashboardProvider).isLoading, isFalse);
        expect(container.read(transactionHistoryProvider).items, isEmpty);
        expect(container.read(transactionHistoryProvider).nextCursor, isNull);
        // Zero extra repository calls triggered by clearing during logout.
        expect(accountRepo.getCurrentAccountCalls, 1);
        expect(txRepo.calls, hasLength(1));
      },
    );

    testWidgets(
      'M-2.D: UnauthenticatedFailure during loadNextPage clears state and redirects to LoginScreen without showing empty state',
      (tester) async {
        final account = _remoteAccount();
        final t1 = DateTime.utc(2026, 11, 25, 10, 0);
        final tx1 = _remoteTx(
          id: '10000000-0000-4000-8000-000000000001',
          accountId: account.id,
          createdAt: t1,
          minorUnits: 4000,
        );
        final cursor = TransactionCursor(createdAt: t1, id: tx1.id);

        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository()
          ..onGetPage = (accountId, limit, reqCursor) async {
            if (reqCursor == null) {
              return Success<TransactionPage>(
                TransactionPage(
                  items: <BankTransaction>[tx1],
                  nextCursor: cursor,
                  hasMore: true,
                ),
              );
            }
            return const Failure<TransactionPage>(
              UnauthenticatedFailure(code: 'session_expired'),
            );
          };

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(find.text('Load More'), findsOneWidget);

        await tester.tap(find.text('Load More'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(find.text('No transactions yet'), findsNothing);
      },
    );

    testWidgets(
      'M-2.E & L-2: vertical scroll near bottom triggers pagination while non-update and horizontal scroll notifications do not',
      (tester) async {
        final account = _remoteAccount();
        final baseTime = DateTime.utc(2026, 11, 25, 12, 0);
        final page1 = List<BankTransaction>.generate(12, (i) {
          final hex = (20 - i).toRadixString(16).padLeft(12, '0');
          return _remoteTx(
            id: '10000000-0000-4000-8000-$hex',
            accountId: account.id,
            createdAt: baseTime.subtract(Duration(minutes: i)),
            minorUnits: (i + 1) * 1000,
            description: 'Row $i',
          );
        });
        final page2Item = _remoteTx(
          id: '10000000-0000-4000-8000-000000000001',
          accountId: account.id,
          createdAt: baseTime.subtract(const Duration(minutes: 30)),
          minorUnits: 99900,
          description: 'Scrolled Page 2',
        );
        final cursor = TransactionCursor(
          createdAt: page1.last.createdAt,
          id: page1.last.id,
        );

        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository()
          ..onGetPage = (accountId, limit, reqCursor) async {
            if (reqCursor == null) {
              return Success<TransactionPage>(
                TransactionPage(
                  items: page1,
                  nextCursor: cursor,
                  hasMore: true,
                ),
              );
            }
            return Success<TransactionPage>(
              TransactionPage(
                items: <BankTransaction>[page2Item],
                nextCursor: null,
                hasMore: false,
              ),
            );
          };

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(txRepo.calls, hasLength(1));

        // Drag vertically to bottom of ActivityTabView to trigger scroll-based pagination.
        final activityScrollable = find.descendant(
          of: find.byType(ActivityTabView),
          matching: find.byType(Scrollable),
        );
        await tester.drag(activityScrollable, const Offset(0, -1500));
        await tester.pumpAndSettle();

        expect(txRepo.calls, hasLength(2));
        expect(txRepo.calls.last.cursor, equals(cursor));
        expect(find.text('+USD 999.00'), findsOneWidget);
      },
    );

    testWidgets(
      'L-2: ActivityTabView ignores non-update and horizontal scroll notifications on short content',
      (tester) async {
        var loadMoreCalls = 0;
        final singleTx = _remoteTx(
          id: '10000000-0000-4000-8000-000000000001',
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          createdAt: DateTime.utc(2026, 11, 25, 10, 0),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: ActivityTabView(
                transactions: <BankTransaction>[singleTx],
                isLoading: false,
                hasMore: true,
                onLoadMore: () => loadMoreCalls += 1,
                onLogout: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scrollViewContext = tester.element(find.byType(CustomScrollView));
        final shortVerticalMetrics = FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 0,
          pixels: 0,
          viewportDimension: 600,
          axisDirection: AxisDirection.down,
          devicePixelRatio: 1.0,
        );
        final horizontalMetrics = FixedScrollMetrics(
          minScrollExtent: 0,
          maxScrollExtent: 200,
          pixels: 200,
          viewportDimension: 300,
          axisDirection: AxisDirection.right,
          devicePixelRatio: 1.0,
        );

        // Non-update notifications on short content must not trigger pagination.
        ScrollStartNotification(
          metrics: shortVerticalMetrics,
          context: scrollViewContext,
        ).dispatch(scrollViewContext);
        ScrollEndNotification(
          metrics: shortVerticalMetrics,
          context: scrollViewContext,
        ).dispatch(scrollViewContext);
        UserScrollNotification(
          metrics: shortVerticalMetrics,
          context: scrollViewContext,
          direction: ScrollDirection.idle,
        ).dispatch(scrollViewContext);

        // Horizontal ScrollUpdateNotification at end must not trigger pagination.
        ScrollUpdateNotification(
          metrics: horizontalMetrics,
          context: scrollViewContext,
          scrollDelta: 10,
        ).dispatch(scrollViewContext);
        await tester.pump();
        expect(loadMoreCalls, 0);

        // Vertical ScrollUpdateNotification near bottom triggers pagination.
        ScrollUpdateNotification(
          metrics: shortVerticalMetrics,
          context: scrollViewContext,
          scrollDelta: 10,
        ).dispatch(scrollViewContext);
        await tester.pump();
        expect(loadMoreCalls, 1);
      },
    );

    testWidgets(
      'Remote Admin can execute Admin Deposit by public account number and reuses idempotencyKey on retry',
      (tester) async {
        final adminAccount = _remoteAccount(
          accountNumber: 'NB-900001',
          minorUnits: 10000,
        );
        var attempts = 0;
        final accountRepo = _RemoteStubAccountRepository();
        accountRepo.isAdmin = true;
        accountRepo.onGetCurrentAccount = () async =>
            Success<BankAccount?>(adminAccount);
        accountRepo.onAdminDeposit = (targetAccount, amount, key) async {
          attempts += 1;
          if (attempts == 1) {
            return const Failure<AdminDepositReceipt>(NetworkFailure());
          }
          return Success<AdminDepositReceipt>(
            AdminDepositReceipt(
              transactionId: 'tx-dep-1',
              accountNumber: targetAccount,
              amount: amount,
              balance: Money.fromMinorUnits(62500, currencyCode: 'USD'),
              performedByUserId: adminAccount.ownerUserId,
              createdAt: DateTime.utc(2026, 11, 26, 12, 0),
            ),
          );
        };
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            'Deposits in Remote Mode are restricted to administrators.',
          ),
          findsNothing,
        );

        await tester.tap(find.text('Deposit'));
        await tester.pumpAndSettle();
        expect(find.text('Admin Deposit'), findsOneWidget);

        final fields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.at(0), 'NB-900002');
        await tester.enterText(fields.at(1), '125.00');

        // First attempt fails with NetworkFailure -> dialog stays open.
        final submitButton = find.widgetWithText(ElevatedButton, 'Deposit');
        await tester.tap(submitButton);
        await tester.pumpAndSettle();
        expect(accountRepo.adminDepositCalls, 1);
        expect(find.byType(AlertDialog), findsOneWidget);

        // Retry reuses exact same idempotency key and succeeds.
        await tester.tap(submitButton);
        await tester.pumpAndSettle();
        expect(accountRepo.adminDepositCalls, 2);
        expect(accountRepo.capturedIdempotencyKeys, hasLength(2));
        expect(
          accountRepo.capturedIdempotencyKeys[0],
          accountRepo.capturedIdempotencyKeys[1],
        );
        expect(accountRepo.lastAdminTargetAccount, 'NB-900002');
        expect(find.byType(AlertDialog), findsNothing);
      },
    );

    testWidgets(
      'Remote active customer can withdraw and transfer via RPCs and refreshes only after confirmed success',
      (tester) async {
        var balance = 50000;
        final accountRepo = _RemoteStubAccountRepository();
        accountRepo.isAdmin = false;
        accountRepo.onGetCurrentAccount = () async => Success<BankAccount?>(
          _remoteAccount(accountNumber: 'NB-900002', minorUnits: balance),
        );
        accountRepo.onWithdraw = (amount, key) async {
          balance -= amount.minorUnits;
          return Success<BankAccount>(
            _remoteAccount(accountNumber: 'NB-900002', minorUnits: balance),
          );
        };
        accountRepo.onTransfer = (recipientNumber, amount, key) async {
          balance -= amount.minorUnits;
          return Success<TransferReceipt>(
            TransferReceipt(
              transferId: 'tr-remote-1',
              senderAccountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
              recipientAccountId: null,
              recipientAccountNumber: recipientNumber,
              senderTransactionId: 'tx-debit-1',
              recipientTransactionId: 'tx-credit-1',
              amount: amount,
              createdAt: DateTime.utc(2026, 11, 26, 12, 0),
            ),
          );
        };
        final txRepo = _RemoteStubTransactionRepository();

        await tester.pumpWidget(
          _buildRemoteDashboard(accountRepo: accountRepo, txRepo: txRepo),
        );
        await tester.pumpAndSettle();

        // Deposit is disabled for ordinary Remote customer; Withdraw & Transfer enabled.
        final tiles = tester
            .widgetList<ActionTileButton>(find.byType(ActionTileButton))
            .toList();
        expect(tiles[0].onTap, isNull);
        expect(tiles[1].onTap, isNotNull);
        expect(tiles[2].onTap, isNotNull);

        await tester.tap(find.text('Withdraw'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          '100.00',
        );
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(find.text('USD 400.00'), findsOneWidget);

        await tester.tap(find.text('Transfer'));
        await tester.pumpAndSettle();
        final transferFields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        final recipientField = tester.widget<TextField>(transferFields.at(0));
        expect(
          recipientField.decoration?.hintText,
          'Recipient Account Number (NB-...)',
        );
        await tester.enterText(transferFields.at(0), 'NB-900003');
        await tester.enterText(transferFields.at(1), '50.00');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();
        expect(find.text('USD 350.00'), findsOneWidget);
      },
    );

    testWidgets(
      'Copy Account Number copies public NB-... number (never internal UUID) from Dashboard and Account tabs, handles clipboard errors, ignores blank values, and fits 320px / 2.0x',
      (tester) async {
        final copiedTexts = <String>[];
        var shouldFailClipboard = false;

        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                if (shouldFailClipboard) {
                  throw PlatformException(
                    code: 'clipboard_error',
                    message: 'Clipboard unavailable',
                  );
                }
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedTexts.add(args['text'] as String);
                return null;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final account = _remoteAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          accountNumber: 'NB-778899',
          minorUnits: 50000,
        );
        final accountRepo = _RemoteStubAccountRepository()
          ..onGetCurrentAccount = () async => Success<BankAccount?>(account);
        final txRepo = _RemoteStubTransactionRepository();

        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2.0),
            ),
            child: _buildRemoteDashboard(
              accountRepo: accountRepo,
              txRepo: txRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // 1. Copy from Home Dashboard BalanceHeroCard.
        await tester.tap(
          find
              .descendant(
                of: find.byType(DashboardScreen),
                matching: find.byTooltip('Copy account number'),
              )
              .first,
        );
        await tester.pumpAndSettle();

        expect(copiedTexts, equals(<String>['NB-778899']));
        expect(
          copiedTexts.single,
          isNot(contains('aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa')),
        );
        expect(find.text('Account number copied'), findsOneWidget);

        // 2. Switch to Account tab and copy from Account ID detail row.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.byTooltip('Copy account number').last);
        await tester.pumpAndSettle();

        expect(copiedTexts, equals(<String>['NB-778899', 'NB-778899']));
        expect(find.text('Account number copied'), findsOneWidget);

        // 3. Clipboard failure must NOT show success SnackBar.
        shouldFailClipboard = true;
        await tester.tap(find.byTooltip('Copy account number').last);
        await tester.pumpAndSettle();

        expect(copiedTexts, hasLength(2));
        expect(find.text('Unable to copy account number'), findsOneWidget);
        expect(find.text('Account number copied'), findsNothing);

        // 4. Empty / whitespace-only values must not invoke Clipboard.setData.
        shouldFailClipboard = false;
        final element = tester.element(find.byType(DashboardScreen));
        expect(await copyAccountNumberToClipboard(element, ''), isFalse);
        expect(await copyAccountNumberToClipboard(element, '   \t '), isFalse);
        expect(copiedTexts, hasLength(2));
      },
    );
  });
}
