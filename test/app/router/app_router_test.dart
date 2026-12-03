import 'dart:async';
import 'dart:typed_data';

import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/card_providers.dart';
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
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/auth/register_screen.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/screens/not_found/route_not_found_screen.dart';
import 'package:bank_systm/presentation/screens/splash/splash_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _StubRemoteCardRepository implements CardRepository {
  FutureOr<Result<List<VirtualCard>>> Function()? onGetCards;

  _StubRemoteCardRepository({this.onGetCards});

  @override
  Future<Result<List<VirtualCard>>> getCards() async {
    if (onGetCards != null) {
      return onGetCards!();
    }
    return const Success<List<VirtualCard>>(<VirtualCard>[]);
  }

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

class _FakeGoTrueAuthClient implements supabase.GoTrueClient {
  final StreamController<supabase.AuthState> controller;
  supabase.Session? sessionToReturn;

  _FakeGoTrueAuthClient({
    StreamController<supabase.AuthState>? controller,
    this.sessionToReturn,
  }) : controller =
           controller ?? StreamController<supabase.AuthState>.broadcast();

  @override
  Stream<supabase.AuthState> get onAuthStateChange => controller.stream;

  @override
  supabase.Session? get currentSession => sessionToReturn;

  @override
  Future<supabase.Session?> getSession() async => sessionToReturn;

  @override
  Future<void> signOut({
    supabase.SignOutScope scope = supabase.SignOutScope.local,
  }) async {
    sessionToReturn = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemoteSupabaseClient implements supabase.SupabaseClient {
  @override
  final supabase.GoTrueClient auth;

  _FakeRemoteSupabaseClient(this.auth);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeRemoteSession implements supabase.Session {
  @override
  final supabase.User user;

  @override
  final bool isExpired;

  _FakeRemoteSession(this.user, {this.isExpired = false});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

supabase.User _fakeSdkUser({
  String id = '11111111-1111-4111-8111-111111111111',
  String email = 'remote@example.com',
}) {
  return supabase.User(
    id: id,
    appMetadata: const <String, dynamic>{},
    userMetadata: const <String, dynamic>{'username': 'remote'},
    aud: 'authenticated',
    email: email,
    createdAt: '2026-11-29T12:00:00.000Z',
  );
}

class _RouteCountObserver extends NavigatorObserver {
  final List<String?> pushedNames = <String?>[];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedNames.add(route.settings.name);
    super.didPush(route, previousRoute);
  }
}

class _StubRemoteAuthRepository implements AuthRepository {
  Result<User?> currentUserResult;
  Result<bool> hasUsersResult;
  Result<RegistrationResult> registerResult;
  int getCurrentUserCalls = 0;
  int logoutCalls = 0;

  _StubRemoteAuthRepository({
    this.currentUserResult = const Success<User?>(null),
    this.hasUsersResult = const Success<bool>(true),
    this.registerResult = const Failure<RegistrationResult>(
      UnexpectedFailure(),
    ),
  });

  @override
  Future<Result<User?>> getCurrentUser() async {
    getCurrentUserCalls += 1;
    return currentUserResult;
  }

  @override
  Future<Result<bool>> hasRegisteredUsers() async => hasUsersResult;

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) async {
    return const Failure<User>(UnexpectedFailure());
  }

  @override
  Future<Result<void>> logout() async {
    logoutCalls += 1;
    currentUserResult = const Success<User?>(null);
    return Result.voidSuccess;
  }

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) async {
    return registerResult;
  }
}

class _StubRemoteAccountRepository implements AccountRepository {
  BankAccount? account;
  FutureOr<Result<BankAccount?>> Function()? onGetCurrentAccount;
  FutureOr<Result<List<BankAccount>>> Function()? onGetAccounts;

  _StubRemoteAccountRepository({
    this.account,
    this.onGetCurrentAccount,
    this.onGetAccounts,
  });

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    if (onGetCurrentAccount != null) {
      return onGetCurrentAccount!();
    }
    return Success<BankAccount?>(account);
  }

  @override
  Future<Result<List<BankAccount>>> getAccounts() async {
    if (onGetAccounts != null) {
      return onGetAccounts!();
    }
    return Success<List<BankAccount>>(
      account == null ? const <BankAccount>[] : <BankAccount>[account!],
    );
  }

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async => const Failure<BankAccount>(NotFoundFailure(resource: 'account'));

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async => const Failure<BankAccount>(UnexpectedFailure());

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async => const Failure<AdminDepositReceipt>(UnexpectedFailure());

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

class _StubRemoteTransactionRepository implements TransactionRepository {
  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async => const Success<List<BankTransaction>>(<BankTransaction>[]);

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    return Success<TransactionPage>(
      TransactionPage(items: const <BankTransaction>[], hasMore: false),
    );
  }
}

void main() {
  const boxName = 'test_app_router_box';
  late Box<Map> box;
  late MockBankingApi api;

  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  Future<void> initMockBackend() async {
    if (Hive.isBoxOpen(boxName)) {
      await box.clear();
      await box.close();
    }
    await Hive.close();
    box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
    final config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: usd(500000),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: usd(100000),
    );
    final store = MockBankStore(box: box, config: config);
    final currentUtcTime = DateTime.utc(2026, 11, 29, 12, 0);
    var accountSeq = 200001;
    var entitySeq = 0;
    api = MockBankingApi(
      store: store,
      clock: () => currentUtcTime,
      accountIdGenerator: () => 'NB-${accountSeq++}',
      idGenerator: (prefix) => '$prefix-${++entitySeq}',
    );
    await api.initialize();
  }

  tearDown(() async {
    if (Hive.isBoxOpen(boxName)) {
      await box.clear();
      await box.close();
    }
    await Hive.close();
  });

  group('resolveAppRedirect', () {
    test('converges in at most one redirect hop with no redirect loops', () {
      const candidateLocations = <String>[
        AppRoutes.rootPath,
        AppRoutes.splashPath,
        AppRoutes.loginPath,
        AppRoutes.registerPath,
        AppRoutes.dashboardPath,
      ];

      for (final status in AuthNavigationStatus.values) {
        for (final location in candidateLocations) {
          final firstRedirect = resolveAppRedirect(
            authStatus: status,
            location: location,
            hasRouteError: false,
          );
          if (firstRedirect != null) {
            final secondRedirect = resolveAppRedirect(
              authStatus: status,
              location: firstRedirect,
              hasRouteError: false,
            );
            expect(
              secondRedirect,
              isNull,
              reason:
                  'Redirect loop detected for $status from $location -> $firstRedirect -> $secondRedirect',
            );
          }
        }
      }
    });

    test(
      'returns null when route resolution produced an unknown-route error',
      () {
        for (final status in AuthNavigationStatus.values) {
          expect(
            resolveAppRedirect(
              authStatus: status,
              location: '/non-existent-route',
              hasRouteError: true,
            ),
            isNull,
          );
        }
      },
    );
  });

  group('GoRouter Mock Mode flows', () {
    testWidgets(
      'launch with no registered users routes Splash -> RegisterScreen',
      (tester) async {
        await initMockBackend();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const NovaBankApp(),
          ),
        );

        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'launch with existing user and no active session routes Splash -> LoginScreen',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'launch with active authenticated session routes Splash -> DashboardScreen',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);
      },
    );

    testWidgets(
      'protected /dashboard route is blocked while unauthenticated (unknown, hasUsers, noUsers)',
      (tester) async {
        await initMockBackend();

        // 1. Unknown status attempting to open /dashboard redirects to /splash.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('guard-unknown'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);

        // 2. Unauthenticated with no users calling go('/dashboard') stays on /register.
        GoRouter.of(
          tester.element(find.byType(RegisterScreen)),
        ).go(AppRoutes.dashboardPath);
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);

        // 3. Unauthenticated with existing users attempting /dashboard redirects to /login.
        await api.register(email: 'alice@example.com', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('guard-has-users'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedHasUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'logout redirects to LoginScreen and blocks returning to /dashboard',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);

        await tester.tap(find.byIcon(Icons.logout));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);

        GoRouter.of(
          tester.element(find.byType(LoginScreen)),
        ).go(AppRoutes.dashboardPath);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets('repeated auth state transitions do not cause redirect loops', (
      tester,
    ) async {
      await initMockBackend();
      await api.register(email: 'alice@example.com', password: 'secret123');
      final observer = _RouteCountObserver();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.unauthenticatedHasUsers,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              AppRoutes.loginPath,
            ),
            appRouterObserversProvider.overrideWithValue([observer]),
          ],
          child: const NovaBankApp(),
        ),
      );
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(LoginScreen)),
      );
      final notifier = container.read(authNavigationProvider.notifier);

      notifier.markAuthenticated();
      notifier.markAuthenticated();
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      notifier.markUnauthenticated(hasRegisteredUsers: true);
      notifier.markUnauthenticated(hasRegisteredUsers: true);
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);

      expect(
        observer.pushedNames.where((name) => name == AppRoutes.dashboardName),
        hasLength(1),
      );
      expect(
        observer.pushedNames.where((name) => name == AppRoutes.loginName),
        hasLength(2),
      );
    });

    testWidgets(
      'Dashboard IndexedStack preserves Home scroll position across bottom tab switches under GoRouter',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');
        for (var i = 0; i < 6; i++) {
          await api.deposit(
            amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
          );
        }

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        final homeScrollable = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        homeScrollable.position.jumpTo(120);
        await tester.pumpAndSettle();
        expect(homeScrollable.position.pixels, 120);

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();

        expect(homeScrollable.position.pixels, 120);
        expect(find.byType(DashboardScreen), findsOneWidget);
      },
    );
  });

  group('GoRouter Remote Mode compatibility', () {
    testWidgets(
      'Splash active remote session routes to DashboardScreen without touching MockBankingApi',
      (tester) async {
        final remoteUser = User(
          id: '11111111-1111-4111-8111-111111111111',
          email: 'remote@example.com',
          username: 'remote',
        );
        final remoteAccount = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: remoteUser.id,
          accountNumber: 'NB-300001',
          balance: Money.fromMinorUnits(250000, currencyCode: 'USD'),
          status: BankAccountStatus.active,
        );
        final authRepo = _StubRemoteAuthRepository(
          currentUserResult: Success<User?>(remoteUser),
        );
        final accountRepo = _StubRemoteAccountRepository(
          account: remoteAccount,
        );
        final txRepo = _StubRemoteTransactionRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              remoteAuthSessionEventsProvider.overrideWithValue(null),
              mockBankingApiProvider.overrideWith(
                (ref) => throw StateError(
                  'Remote mode must never use MockBankingApi',
                ),
              ),
              authRepositoryProvider.overrideWithValue(authRepo),
              accountRepositoryProvider.overrideWithValue(accountRepo),
              transactionRepositoryProvider.overrideWithValue(txRepo),
              cardRepositoryProvider.overrideWithValue(
                _StubRemoteCardRepository(),
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 2500.00'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.logout));
        await tester.pumpAndSettle();

        expect(authRepo.logoutCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'unauthenticated remote Splash routes to LoginScreen and blocks /dashboard',
      (tester) async {
        final authRepo = _StubRemoteAuthRepository(
          currentUserResult: const Success<User?>(null),
          hasUsersResult: const Success<bool>(true),
        );
        final accountRepo = _StubRemoteAccountRepository();
        final txRepo = _StubRemoteTransactionRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              remoteAuthSessionEventsProvider.overrideWithValue(null),
              mockBankingApiProvider.overrideWith(
                (ref) => throw StateError(
                  'Remote mode must never use MockBankingApi',
                ),
              ),
              authRepositoryProvider.overrideWithValue(authRepo),
              accountRepositoryProvider.overrideWithValue(accountRepo),
              transactionRepositoryProvider.overrideWithValue(txRepo),
              cardRepositoryProvider.overrideWithValue(
                _StubRemoteCardRepository(),
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);

        GoRouter.of(
          tester.element(find.byType(LoginScreen)),
        ).go(AppRoutes.dashboardPath);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );
  });

  group('Unknown route handling', () {
    testWidgets(
      'unauthenticated unknown route renders RouteNotFoundScreen and returns to LoginScreen',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedHasUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                '/unknown/path',
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
        expect(find.text('Page Not Found'), findsOneWidget);
        expect(
          find.text('No route exists for "/unknown/path".'),
          findsOneWidget,
        );
        expect(find.byType(DashboardScreen), findsNothing);

        await tester.tap(find.text('Return to Nova Bank'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'authenticated unknown route renders RouteNotFoundScreen and returns to DashboardScreen',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        GoRouter.of(
          tester.element(find.byType(DashboardScreen)),
        ).go('/missing-page');
        await tester.pumpAndSettle();

        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
        expect(
          find.text('No route exists for "/missing-page".'),
          findsOneWidget,
        );

        await tester.tap(find.text('Return to Nova Bank'));
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
      },
    );
  });

  group('Phase 01.2 session synchronization and edge-case coverage', () {
    testWidgets(
      '1. external Remote sign-out while authenticated clears cached dashboard state and redirects to LoginScreen',
      (tester) async {
        final sdkUser = _fakeSdkUser();
        final activeSession = _FakeRemoteSession(sdkUser);
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(
          controller: controller,
          sessionToReturn: activeSession,
        );
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);
        final account = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: sdkUser.id,
          accountNumber: 'NB-300001',
          balance: usd(250000),
          status: BankAccountStatus.active,
        );
        final accountRepo = _StubRemoteAccountRepository(account: account);
        final txRepo = _StubRemoteTransactionRepository();
        final cardRepo = _StubRemoteCardRepository(
          onGetCards: () => Success<List<VirtualCard>>(<VirtualCard>[
            VirtualCard(
              id: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
              ownerUserId: sdkUser.id,
              accountId: account.id,
              kind: VirtualCardKind.defaultCard,
              displayNumber: 'NV-DEMO-1111-2222',
              last4: '2222',
              expiryMonth: 12,
              expiryYear: 2030,
              createdAt: DateTime.utc(2026, 12, 3),
            ),
          ]),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              mockBankingApiProvider.overrideWith(
                (ref) => throw StateError(
                  'Remote mode must never use MockBankingApi',
                ),
              ),
              supabaseClientProvider.overrideWithValue(fakeClient),
              accountRepositoryProvider.overrideWithValue(accountRepo),
              transactionRepositoryProvider.overrideWithValue(txRepo),
              cardRepositoryProvider.overrideWithValue(cardRepo),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 2500.00'), findsOneWidget);

        final container = ProviderScope.containerOf(
          tester.element(find.byType(DashboardScreen)),
        );
        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
        );
        final txSub = container.listen(transactionHistoryProvider, (_, _) {});
        final cardsSub = container.listen(cardsProvider, (_, _) {});
        final activeAccountsSub = container.listen(
          activeAccountsProvider,
          (_, _) {},
        );
        addTearDown(accountSub.close);
        addTearDown(txSub.close);
        addTearDown(cardsSub.close);
        addTearDown(activeAccountsSub.close);
        expect(container.read(cardsProvider).cards, hasLength(1));
        expect(container.read(activeAccountsProvider).accounts, hasLength(1));
        final initialEpoch = container.read(authSessionEpochProvider);

        controller.add(
          const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(container.read(accountDashboardProvider).account, isNull);
        expect(container.read(accountDashboardProvider).isLoading, isFalse);
        expect(container.read(transactionHistoryProvider).items, isEmpty);
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(container.read(cardsProvider).isLoading, isFalse);
        expect(container.read(cardsProvider).failure, isNull);
        expect(container.read(activeAccountsProvider).accounts, isEmpty);
        expect(
          container.read(activeAccountsProvider).defaultSelectedAccountId,
          isNull,
        );
        // Teardown must not bump session epoch and trigger spurious refetches.
        expect(container.read(authSessionEpochProvider), initialEpoch);

        GoRouter.of(
          tester.element(find.byType(LoginScreen)),
        ).go(AppRoutes.dashboardPath);
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      '1a. external Remote sign-out safely ignores uninitialized providers and explicitly clears cards/activeAccounts even when account is already null',
      (tester) async {
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(controller: controller);
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);
        final accountRepo = _StubRemoteAccountRepository(
          onGetCurrentAccount: () =>
              const Failure<BankAccount?>(NetworkFailure()),
        );
        final txRepo = _StubRemoteTransactionRepository();
        final cardRepo = _StubRemoteCardRepository();

        // Part A: Uninitialized dashboard/card providers do not throw on signedOut.
        final uninitializedContainer = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            supabaseClientProvider.overrideWithValue(fakeClient),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            transactionRepositoryProvider.overrideWithValue(txRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.authenticated,
            ),
          ],
        );
        addTearDown(uninitializedContainer.dispose);
        expect(
          uninitializedContainer.read(authNavigationProvider),
          AuthNavigationStatus.authenticated,
        );
        expect(uninitializedContainer.read(cardsProvider.exists), isFalse);
        expect(
          uninitializedContainer.read(activeAccountsProvider.exists),
          isFalse,
        );

        controller.add(
          const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
        );
        await tester.pump();
        await tester.pump();
        expect(
          uninitializedContainer.read(authNavigationProvider),
          AuthNavigationStatus.unauthenticatedHasUsers,
        );

        // Part B: With account == null (failed load) and initialized card/activeAccounts
        // listeners holding error/stale state, signedOut still resets both to idle.
        final signOutController =
            StreamController<supabase.AuthState>.broadcast();
        addTearDown(signOutController.close);
        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            supabaseClientProvider.overrideWithValue(
              _FakeRemoteSupabaseClient(
                _FakeGoTrueAuthClient(controller: signOutController),
              ),
            ),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            transactionRepositoryProvider.overrideWithValue(txRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.authenticated,
            ),
          ],
        );
        addTearDown(container.dispose);

        expect(
          container.read(authNavigationProvider),
          AuthNavigationStatus.authenticated,
        );
        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
        );
        final cardsSub = container.listen(cardsProvider, (_, _) {});
        final activeSub = container.listen(activeAccountsProvider, (_, _) {});
        addTearDown(accountSub.close);
        addTearDown(cardsSub.close);
        addTearDown(activeSub.close);
        await tester.pump();
        await tester.pump();

        expect(container.read(accountDashboardProvider).account, isNull);
        expect(
          container.read(accountDashboardProvider).failure,
          isA<NetworkFailure>(),
        );

        // Populate failure state into cardsProvider and activeAccountsProvider directly
        // via refresh failures while account remains null.
        cardRepo.onGetCards = () =>
            const Failure<List<VirtualCard>>(NetworkFailure());
        accountRepo.onGetAccounts = () =>
            const Failure<List<BankAccount>>(NetworkFailure());
        await container.read(cardsProvider.notifier).refresh();
        await container.read(activeAccountsProvider.notifier).refresh();
        expect(container.read(cardsProvider).failure, isA<NetworkFailure>());
        expect(
          container.read(activeAccountsProvider).failure,
          isA<NetworkFailure>(),
        );

        signOutController.add(
          const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
        );
        await tester.pump();
        await tester.pump();

        expect(
          container.read(authNavigationProvider),
          AuthNavigationStatus.unauthenticatedHasUsers,
        );
        expect(container.read(cardsProvider).failure, isNull);
        expect(container.read(cardsProvider).isLoading, isFalse);
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(container.read(activeAccountsProvider).failure, isNull);
        expect(container.read(activeAccountsProvider).isLoading, isFalse);
        expect(container.read(activeAccountsProvider).accounts, isEmpty);
      },
    );

    testWidgets(
      '1b. sign-out while card load is in flight prevents stale User 1 leakage into User 2 session',
      (tester) async {
        final user1 = _fakeSdkUser(
          id: '11111111-1111-4111-8111-111111111111',
          email: 'user1@example.com',
        );
        final user2 = _fakeSdkUser(
          id: '22222222-2222-4222-8222-222222222222',
          email: 'user2@example.com',
        );
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(
          controller: controller,
          sessionToReturn: _FakeRemoteSession(user1),
        );
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);

        final user1Account = BankAccount(
          id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ownerUserId: user1.id,
          accountNumber: 'NB-311111',
          balance: usd(100000),
          status: BankAccountStatus.active,
        );
        final user2Account = BankAccount(
          id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
          ownerUserId: user2.id,
          accountNumber: 'NB-322222',
          balance: usd(420000),
          status: BankAccountStatus.active,
        );
        final user1Card = VirtualCard(
          id: 'cccccccc-cccc-4ccc-8ccc-111111111111',
          ownerUserId: user1.id,
          accountId: user1Account.id,
          kind: VirtualCardKind.defaultCard,
          displayNumber: 'NV-DEMO-1111-1111',
          last4: '1111',
          expiryMonth: 12,
          expiryYear: 2030,
          createdAt: DateTime.utc(2026, 12, 3),
        );
        final user2Card = VirtualCard(
          id: 'dddddddd-dddd-4ddd-8ddd-222222222222',
          ownerUserId: user2.id,
          accountId: user2Account.id,
          kind: VirtualCardKind.defaultCard,
          displayNumber: 'NV-DEMO-2222-2222',
          last4: '2222',
          expiryMonth: 12,
          expiryYear: 2030,
          createdAt: DateTime.utc(2026, 12, 3, 1),
        );

        final user1CardsCompleter = Completer<Result<List<VirtualCard>>>();
        var activeUserNumber = 1;

        final accountRepo = _StubRemoteAccountRepository(
          onGetCurrentAccount: () => Success<BankAccount?>(
            activeUserNumber == 1 ? user1Account : user2Account,
          ),
          onGetAccounts: () => Success<List<BankAccount>>(<BankAccount>[
            activeUserNumber == 1 ? user1Account : user2Account,
          ]),
        );
        final cardRepo = _StubRemoteCardRepository(
          onGetCards: () {
            if (activeUserNumber == 1) {
              return user1CardsCompleter.future;
            }
            return Success<List<VirtualCard>>(<VirtualCard>[user2Card]);
          },
        );
        final txRepo = _StubRemoteTransactionRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              mockBankingApiProvider.overrideWith(
                (ref) => throw StateError(
                  'Remote mode must never use MockBankingApi',
                ),
              ),
              supabaseClientProvider.overrideWithValue(fakeClient),
              accountRepositoryProvider.overrideWithValue(accountRepo),
              transactionRepositoryProvider.overrideWithValue(txRepo),
              cardRepositoryProvider.overrideWithValue(cardRepo),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.byType(DashboardScreen), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(DashboardScreen)),
        );
        final cardsSub = container.listen(cardsProvider, (_, _) {});
        final activeSub = container.listen(activeAccountsProvider, (_, _) {});
        addTearDown(cardsSub.close);
        addTearDown(activeSub.close);

        // User 1 card request is still in flight.
        expect(container.read(cardsProvider).isLoading, isTrue);

        // External Remote sign-out occurs before User 1 cards complete.
        controller.add(
          const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(container.read(cardsProvider).isLoading, isFalse);
        expect(container.read(activeAccountsProvider).accounts, isEmpty);

        // Stale User 1 cards response resolves after sign-out — must NOT repopulate.
        user1CardsCompleter.complete(
          Success<List<VirtualCard>>(<VirtualCard>[user1Card]),
        );
        await tester.pump();
        await tester.pump();
        expect(container.read(cardsProvider).cards, isEmpty);

        // User 2 signs in -> loads ONLY User 2 cards and active accounts.
        activeUserNumber = 2;
        final user2Session = _FakeRemoteSession(user2);
        fakeAuthClient.sessionToReturn = user2Session;
        controller.add(
          supabase.AuthState(supabase.AuthChangeEvent.signedIn, user2Session),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 4200.00'), findsOneWidget);
        expect(
          container.read(cardsProvider).cards,
          equals(<VirtualCard>[user2Card]),
        );
        expect(
          container.read(activeAccountsProvider).accounts.single.id,
          user2Account.id,
        );
      },
    );

    testWidgets(
      '2. external Remote sign-in while unauthenticated bumps session epoch once and redirects to DashboardScreen',
      (tester) async {
        final sdkUser = _fakeSdkUser();
        final activeSession = _FakeRemoteSession(sdkUser);
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(controller: controller);
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);
        final accountRepo = _StubRemoteAccountRepository(
          account: BankAccount(
            id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            ownerUserId: sdkUser.id,
            accountNumber: 'NB-300002',
            balance: usd(180000),
            status: BankAccountStatus.active,
          ),
        );
        final txRepo = _StubRemoteTransactionRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              mockBankingApiProvider.overrideWith(
                (ref) => throw StateError(
                  'Remote mode must never use MockBankingApi',
                ),
              ),
              supabaseClientProvider.overrideWithValue(fakeClient),
              accountRepositoryProvider.overrideWithValue(accountRepo),
              transactionRepositoryProvider.overrideWithValue(txRepo),
              cardRepositoryProvider.overrideWithValue(
                _StubRemoteCardRepository(),
              ),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedHasUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.loginPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(LoginScreen)),
        );
        expect(container.read(authSessionEpochProvider), 0);

        controller.add(
          supabase.AuthState(supabase.AuthChangeEvent.signedIn, activeSession),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 1800.00'), findsOneWidget);
        expect(container.read(authSessionEpochProvider), 1);

        // A redundant signedIn while already authenticated must not bump again.
        controller.add(
          supabase.AuthState(supabase.AuthChangeEvent.signedIn, activeSession),
        );
        await tester.pumpAndSettle();
        expect(container.read(authSessionEpochProvider), 1);
      },
    );

    testWidgets(
      '3. initial Supabase session event does not interfere with Splash resolution',
      (tester) async {
        final sdkUser = _fakeSdkUser();
        final activeSession = _FakeRemoteSession(sdkUser);
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(
          controller: controller,
          sessionToReturn: activeSession,
        );
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);
        final authRepo = _StubRemoteAuthRepository(
          currentUserResult: const Success<User?>(null),
          hasUsersResult: const Success<bool>(true),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              supabaseClientProvider.overrideWithValue(fakeClient),
              authRepositoryProvider.overrideWithValue(authRepo),
              accountRepositoryProvider.overrideWithValue(
                _StubRemoteAccountRepository(),
              ),
              transactionRepositoryProvider.overrideWithValue(
                _StubRemoteTransactionRepository(),
              ),
              cardRepositoryProvider.overrideWithValue(
                _StubRemoteCardRepository(),
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        expect(find.byType(SplashScreen), findsOneWidget);

        // Emit initialSession (even with an active session) while Splash is checking.
        controller.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.initialSession,
            activeSession,
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));

        // Splash must still own initial session resolution and remain visible.
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);

        await tester.pump(const Duration(milliseconds: 1600));
        await tester.pumpAndSettle();

        // Since AuthRepository reported null, Splash routes to LoginScreen.
        expect(authRepo.getCurrentUserCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      '4. token refresh does not cause navigation or session epoch changes, while expired refresh redirects to Login',
      (tester) async {
        final sdkUser = _fakeSdkUser();
        final activeSession = _FakeRemoteSession(sdkUser);
        final expiredSession = _FakeRemoteSession(sdkUser, isExpired: true);
        final controller = StreamController<supabase.AuthState>.broadcast();
        addTearDown(controller.close);
        final fakeAuthClient = _FakeGoTrueAuthClient(
          controller: controller,
          sessionToReturn: activeSession,
        );
        final fakeClient = _FakeRemoteSupabaseClient(fakeAuthClient);
        final observer = _RouteCountObserver();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              supabaseClientProvider.overrideWithValue(fakeClient),
              accountRepositoryProvider.overrideWithValue(
                _StubRemoteAccountRepository(
                  account: BankAccount(
                    id: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
                    ownerUserId: sdkUser.id,
                    accountNumber: 'NB-300003',
                    balance: usd(90000),
                    status: BankAccountStatus.active,
                  ),
                ),
              ),
              transactionRepositoryProvider.overrideWithValue(
                _StubRemoteTransactionRepository(),
              ),
              cardRepositoryProvider.overrideWithValue(
                _StubRemoteCardRepository(),
              ),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
              appRouterObserversProvider.overrideWithValue([observer]),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(DashboardScreen)),
        );
        final initialPushCount = observer.pushedNames.length;
        expect(container.read(authSessionEpochProvider), 0);

        controller.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.tokenRefreshed,
            activeSession,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(container.read(authSessionEpochProvider), 0);
        expect(observer.pushedNames.length, initialPushCount);

        // An expired session emitted on tokenRefreshed maps to signedOut.
        controller.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.tokenRefreshed,
            expiredSession,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      '5. RegistrationConfirmationRequired keeps Dashboard protected',
      (tester) async {
        final authRepo = _StubRemoteAuthRepository(
          registerResult: const Success<RegistrationResult>(
            RegistrationConfirmationRequired(email: 'alice@example.com'),
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              remoteAuthSessionEventsProvider.overrideWithValue(null),
              authRepositoryProvider.overrideWithValue(authRepo),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedHasUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.registerPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.text('Create Account'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(
          find.text(
            'Check alice@example.com to confirm your account before logging in.',
          ),
          findsOneWidget,
        );
        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);

        GoRouter.of(
          tester.element(find.byType(RegisterScreen)),
        ).go(AppRoutes.dashboardPath);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      '6. authenticated users attempting to visit /login or /register are redirected to /dashboard',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.authenticated,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.dashboardPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        final router = GoRouter.of(
          tester.element(find.byType(DashboardScreen)),
        );

        router.go(AppRoutes.loginPath);
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);

        router.go(AppRoutes.registerPath);
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.byType(RegisterScreen), findsNothing);
      },
    );

    testWidgets(
      '7. RouteNotFoundScreen returns correctly for unknown and unauthenticatedNoUsers states',
      (tester) async {
        await initMockBackend();

        // A. AuthNavigationStatus.unknown -> SplashScreen.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('404-unknown'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unknown,
              ),
              appRouterInitialLocationProvider.overrideWithValue('/bad-route'),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
        await tester.tap(find.text('Return to Nova Bank'));
        await tester.pump();
        await tester.pump();
        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byType(RegisterScreen), findsOneWidget);

        // B. AuthNavigationStatus.unauthenticatedNoUsers -> RegisterScreen.
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('404-no-users'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedNoUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue('/bad-route'),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
        await tester.tap(find.text('Return to Nova Bank'));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
      },
    );

    testWidgets('8. root route / resolves appropriately for each auth state', (
      tester,
    ) async {
      await initMockBackend();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('root-unknown'),
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            appRouterInitialLocationProvider.overrideWithValue(
              AppRoutes.rootPath,
            ),
          ],
          child: const NovaBankApp(),
        ),
      );
      expect(find.byType(SplashScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byType(RegisterScreen), findsOneWidget);

      await api.register(email: 'alice@example.com', password: 'secret123');

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('root-authenticated'),
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.authenticated,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              AppRoutes.rootPath,
            ),
          ],
          child: const NovaBankApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('root-has-users'),
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.unauthenticatedHasUsers,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              AppRoutes.rootPath,
            ),
          ],
          child: const NovaBankApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('9. query parameters do not bypass route protection', (
      tester,
    ) async {
      await initMockBackend();
      await api.register(email: 'alice@example.com', password: 'secret123');
      await api.logout();

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('query-unauth'),
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.unauthenticatedHasUsers,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              '${AppRoutes.dashboardPath}?tab=activity&bypass=1',
            ),
          ],
          child: const NovaBankApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(DashboardScreen), findsNothing);

      await api.login(email: 'alice@example.com', password: 'secret123');

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('query-auth'),
          overrides: [
            mockBankingApiProvider.overrideWithValue(api),
            initialAuthNavigationStatusProvider.overrideWithValue(
              AuthNavigationStatus.authenticated,
            ),
            appRouterInitialLocationProvider.overrideWithValue(
              '${AppRoutes.loginPath}?next=/dashboard',
            ),
          ],
          child: const NovaBankApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });

    test(
      '10. router provider disposal disposes cleanly and cancels remote auth subscription',
      () async {
        await initMockBackend();

        // Mock Mode container disposal.
        final mockContainer = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        mockContainer.read(appRouterProvider);
        expect(mockContainer.dispose, returnsNormally);

        // Remote Mode container disposal verifies StreamSubscription.cancel().
        var cancelCalls = 0;
        final controller = StreamController<supabase.AuthState>.broadcast(
          onCancel: () {
            cancelCalls += 1;
          },
        );
        addTearDown(controller.close);
        final fakeClient = _FakeRemoteSupabaseClient(
          _FakeGoTrueAuthClient(controller: controller),
        );
        final remoteContainer = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            supabaseClientProvider.overrideWithValue(fakeClient),
          ],
        );

        remoteContainer.read(appRouterProvider);
        expect(controller.hasListener, isTrue);

        remoteContainer.dispose();
        await pumpEventQueue();
        expect(cancelCalls, 1);
      },
    );

    testWidgets(
      '11. Splash timer is cancelled when SplashScreen is disposed early',
      (tester) async {
        final authRepo = _StubRemoteAuthRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              remoteAuthSessionEventsProvider.overrideWithValue(null),
              authRepositoryProvider.overrideWithValue(authRepo),
            ],
            child: const MaterialApp(home: SplashScreen()),
          ),
        );

        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byType(SplashScreen), findsOneWidget);

        // Unmount SplashScreen before the 2-second timer completes.
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 3));

        expect(authRepo.getCurrentUserCalls, 0);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '12. Mock Mode isolation never reads supabaseClientProvider or remote auth streams',
      (tester) async {
        await initMockBackend();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.mock),
              mockBankingApiProvider.overrideWithValue(api),
              supabaseClientProvider.overrideWith(
                (ref) => throw StateError(
                  'Mock Mode must never read supabaseClientProvider',
                ),
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
      },
    );
  });
}
