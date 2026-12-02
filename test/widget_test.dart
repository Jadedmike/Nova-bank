import 'dart:async';
import 'dart:typed_data';

import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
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
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/auth_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/core/theme/app_glass_theme.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_account_repository.dart';
import 'package:bank_systm/data/repositories/mock_transaction_repository.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/auth/register_screen.dart';
import 'package:bank_systm/presentation/screens/home/account_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/activity_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/screens/splash/splash_screen.dart';
import 'package:bank_systm/presentation/utils/banking_failure_message_mapper.dart';
import 'package:bank_systm/presentation/widgets/ambient_background.dart';
import 'package:bank_systm/presentation/widgets/glass_container.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

class _ControlledAuthRepository implements AuthRepository {
  int getCurrentUserCalls = 0;
  int hasRegisteredUsersCalls = 0;
  int registerCalls = 0;
  int loginCalls = 0;
  int logoutCalls = 0;

  Completer<Result<User?>>? pendingGetCurrentUser;
  Completer<Result<bool>>? pendingHasRegisteredUsers;
  Completer<Result<RegistrationResult>>? pendingRegister;
  Completer<Result<User>>? pendingLogin;
  Completer<Result<void>>? pendingLogout;

  Result<bool> hasRegisteredUsersResult = const Success<bool>(false);
  Result<User?> getCurrentUserResult = const Success<User?>(null);
  Result<RegistrationResult> registerResult = Success<RegistrationResult>(
    RegistrationAuthenticated(User(id: 'usr-1', username: 'Alice')),
  );
  Result<User> loginResult = Success<User>(
    User(id: 'usr-1', username: 'Alice'),
  );
  Result<void> logoutResult = Result.voidSuccess;

  @override
  Future<Result<bool>> hasRegisteredUsers() {
    hasRegisteredUsersCalls += 1;
    final pending = pendingHasRegisteredUsers;
    if (pending != null) {
      return pending.future;
    }
    return Future<Result<bool>>.value(hasRegisteredUsersResult);
  }

  @override
  Future<Result<User?>> getCurrentUser() {
    getCurrentUserCalls += 1;
    final pending = pendingGetCurrentUser;
    if (pending != null) {
      return pending.future;
    }
    return Future<Result<User?>>.value(getCurrentUserResult);
  }

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) {
    registerCalls += 1;
    final pending = pendingRegister;
    if (pending != null) {
      return pending.future;
    }
    return Future<Result<RegistrationResult>>.value(registerResult);
  }

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) {
    loginCalls += 1;
    final pending = pendingLogin;
    if (pending != null) {
      return pending.future;
    }
    return Future<Result<User>>.value(loginResult);
  }

  @override
  Future<Result<void>> logout() {
    logoutCalls += 1;
    final pending = pendingLogout;
    if (pending != null) {
      return pending.future;
    }
    return Future<Result<void>>.value(logoutResult);
  }
}

class _LoginRouteNavigationCounterObserver extends NavigatorObserver {
  int loginNavigationCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route.settings.name == AppRoutes.loginName) {
      loginNavigationCount += 1;
    }
    super.didPush(route, previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (newRoute?.settings.name == AppRoutes.loginName) {
      loginNavigationCount += 1;
    }
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
  }
}

class _CountingAccountRepository implements AccountRepository {
  final AccountRepository _delegate;

  int getCurrentAccountCalls = 0;
  int depositCalls = 0;
  int withdrawCalls = 0;
  int transferCalls = 0;
  final List<String> depositIdempotencyKeys = <String>[];

  Completer<Result<BankAccount?>>? pendingGetCurrentAccount;
  Result<BankAccount>? nextDepositOverride;
  Result<BankAccount>? nextWithdrawOverride;
  Result<TransferReceipt>? nextTransferOverride;

  _CountingAccountRepository(this._delegate);

  @override
  Future<Result<bool>> isCurrentUserAdmin() => _delegate.isCurrentUserAdmin();

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) => _delegate.adminDeposit(
    targetAccountNumber: targetAccountNumber,
    amount: amount,
    idempotencyKey: idempotencyKey,
    description: description,
  );

  @override
  Future<Result<List<BankAccount>>> getAccounts() => _delegate.getAccounts();

  @override
  Future<Result<BankAccount>> getAccountById({required String accountId}) =>
      _delegate.getAccountById(accountId: accountId);

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) => _delegate.provisionPrimaryAccount(currencyCode: currencyCode);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() {
    getCurrentAccountCalls += 1;
    final pending = pendingGetCurrentAccount;
    if (pending != null) {
      pendingGetCurrentAccount = null;
      return pending.future;
    }
    return _delegate.getCurrentAccount();
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) {
    depositCalls += 1;
    depositIdempotencyKeys.add(idempotencyKey);
    final overrideResult = nextDepositOverride;
    if (overrideResult != null) {
      nextDepositOverride = null;
      return Future<Result<BankAccount>>.value(overrideResult);
    }
    return _delegate.deposit(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) {
    withdrawCalls += 1;
    final overrideResult = nextWithdrawOverride;
    if (overrideResult != null) {
      nextWithdrawOverride = null;
      return Future<Result<BankAccount>>.value(overrideResult);
    }
    return _delegate.withdraw(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) {
    transferCalls += 1;
    final overrideResult = nextTransferOverride;
    if (overrideResult != null) {
      nextTransferOverride = null;
      return Future<Result<TransferReceipt>>.value(overrideResult);
    }
    return _delegate.transfer(
      recipientAccountId: recipientAccountId,
      amount: amount,
      idempotencyKey: idempotencyKey,
    );
  }
}

class _CountingTransactionRepository implements TransactionRepository {
  final TransactionRepository _delegate;

  int getTransactionsCalls = 0;

  _CountingTransactionRepository(this._delegate);

  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) {
    getTransactionsCalls += 1;
    return _delegate.getTransactions(accountId: accountId);
  }

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) {
    getTransactionsCalls += 1;
    return _delegate.getTransactionsPage(
      accountId: accountId,
      limit: limit,
      cursor: cursor,
    );
  }
}

void main() {
  const boxName = 'widget_migration_test_box';
  late Box<Map> box;
  late MockBankStore store;
  late DateTime currentUtcTime;
  late MockBankingApi api;

  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  Future<void> initTestBackend() async {
    await Hive.close();
    box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
    final config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: usd(500000),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: usd(100000),
    );
    store = MockBankStore(box: box, config: config);
    currentUtcTime = DateTime.utc(2026, 11, 19, 12, 0);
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

  Widget buildAppWithApi({Widget? home}) {
    if (home == null) {
      return ProviderScope(
        overrides: [mockBankingApiProvider.overrideWithValue(api)],
        child: const NovaBankApp(),
      );
    }

    if (home is RegisterScreen) {
      return ProviderScope(
        overrides: [
          mockBankingApiProvider.overrideWithValue(api),
          initialAuthNavigationStatusProvider.overrideWithValue(
            AuthNavigationStatus.unauthenticatedNoUsers,
          ),
          appRouterInitialLocationProvider.overrideWithValue(
            AppRoutes.registerPath,
          ),
        ],
        child: const NovaBankApp(),
      );
    }

    if (home is LoginScreen) {
      return ProviderScope(
        overrides: [
          mockBankingApiProvider.overrideWithValue(api),
          initialAuthNavigationStatusProvider.overrideWithValue(
            AuthNavigationStatus.unauthenticatedHasUsers,
          ),
          appRouterInitialLocationProvider.overrideWithValue(
            AppRoutes.loginPath,
          ),
        ],
        child: const NovaBankApp(),
      );
    }

    if (home is DashboardScreen) {
      return ProviderScope(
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
      );
    }

    return ProviderScope(
      overrides: [mockBankingApiProvider.overrideWithValue(api)],
      child: MaterialApp(home: home),
    );
  }

  group('SplashScreen Riverpod migration', () {
    testWidgets(
      'displays initial SplashScreen branding and routes new user without registered users to RegisterScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        await tester.pumpWidget(buildAppWithApi());

        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.text('Nova Bank'), findsOneWidget);
        expect(find.byType(RegisterScreen), findsNothing);
        expect(find.byType(LoginScreen), findsNothing);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.text('Create your account'), findsOneWidget);
      },
    );

    testWidgets(
      'routes registered user without active session to LoginScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(buildAppWithApi());

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('Login to your account'), findsOneWidget);
      },
    );

    testWidgets('routes user with active session directly to DashboardScreen', (
      WidgetTester tester,
    ) async {
      await initTestBackend();
      await api.register(username: 'Alice', password: 'secret123');

      await tester.pumpWidget(buildAppWithApi());

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.text('USD 5000.00'), findsOneWidget);
      expect(find.text('Account ID: NB-200001'), findsOneWidget);
    });

    testWidgets(
      'getCurrentUser Failure does not call hasRegisteredUsers, remains on SplashScreen with error, and retries to correct screen',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..getCurrentUserResult = const Failure<User?>(
            StorageFailure(operation: 'get_current_user'),
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(controlledAuth.getCurrentUserCalls, 1);
        expect(controlledAuth.hasRegisteredUsersCalls, 0);
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.byType(RegisterScreen), findsNothing);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(find.text('Storage error. Please try again.'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // Retry with concurrent tap protection and resolve to LoginScreen.
        final retryCompleter = Completer<Result<User?>>();
        controlledAuth.pendingGetCurrentUser = retryCompleter;
        controlledAuth.hasRegisteredUsersResult = const Success<bool>(true);

        await tester.tap(find.text('Retry'));
        await tester.pump();
        await tester.tap(find.text('Retry'), warnIfMissed: false);
        await tester.pump();

        expect(controlledAuth.getCurrentUserCalls, 2);

        controlledAuth.pendingGetCurrentUser = null;
        retryCompleter.complete(const Success<User?>(null));
        await tester.pumpAndSettle();

        expect(controlledAuth.hasRegisteredUsersCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'hasRegisteredUsers Failure does not navigate to RegisterScreen, remains on SplashScreen with error, and retries to RegisterScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..getCurrentUserResult = const Success<User?>(null)
          ..hasRegisteredUsersResult = const Failure<bool>(
            StorageFailure(operation: 'has_registered_users'),
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(controlledAuth.getCurrentUserCalls, 1);
        expect(controlledAuth.hasRegisteredUsersCalls, 1);
        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.byType(RegisterScreen), findsNothing);
        expect(find.byType(LoginScreen), findsNothing);
        expect(find.text('Storage error. Please try again.'), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // Retry after storage recovery routes to RegisterScreen when no users exist.
        controlledAuth.hasRegisteredUsersResult = const Success<bool>(false);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(controlledAuth.getCurrentUserCalls, 2);
        expect(controlledAuth.hasRegisteredUsersCalls, 2);
        expect(find.byType(RegisterScreen), findsOneWidget);
      },
    );

    testWidgets(
      'displays loading indicator and Checking session... during initial restoration',
      (WidgetTester tester) async {
        await initTestBackend();
        await tester.pumpWidget(buildAppWithApi());

        expect(find.byIcon(Icons.account_balance_rounded), findsOneWidget);
        expect(find.text('Nova Bank'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('Checking session...'), findsOneWidget);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'error card renders error icon, shows loading and disabled Retry while pending, and prevents duplicate requests',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..getCurrentUserResult = const Failure<User?>(
            StorageFailure(operation: 'get_current_user'),
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.error_outline), findsOneWidget);
        expect(find.text('Storage error. Please try again.'), findsOneWidget);

        final retryCompleter = Completer<Result<User?>>();
        controlledAuth.pendingGetCurrentUser = retryCompleter;
        controlledAuth.hasRegisteredUsersResult = const Success<bool>(true);

        await tester.tap(find.text('Retry'));
        await tester.pump();
        await tester.tap(find.text('Retry'), warnIfMissed: false);
        await tester.pump();

        expect(controlledAuth.getCurrentUserCalls, 2);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Retry'),
              )
              .onPressed,
          isNull,
        );

        controlledAuth.pendingGetCurrentUser = null;
        retryCompleter.complete(const Success<User?>(null));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'renders loading and error states without overflow at 320x640 and 480x320 with 2.0x text scale',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..getCurrentUserResult = const Failure<User?>(
            StorageFailure(operation: 'get_current_user'),
          );
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        for (final size in <Size>[const Size(320, 640), const Size(480, 320)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                mockBankingApiProvider.overrideWithValue(api),
                authRepositoryProvider.overrideWithValue(controlledAuth),
              ],
              child: MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2.0),
                  ),
                  child: SplashScreen(key: ValueKey<Size>(size)),
                ),
              ),
            ),
          );

          expect(find.text('Nova Bank'), findsOneWidget);
          expect(find.text('Checking session...'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
          expect(find.byIcon(Icons.error_outline), findsOneWidget);
          expect(find.text('Retry'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'integrates AmbientBackground and GlassContainer with enableBlur toggle',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..getCurrentUserResult = const Failure<User?>(
            StorageFailure(operation: 'get_current_user'),
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const NovaBankApp(),
          ),
        );

        expect(find.byType(AmbientBackground), findsOneWidget);
        expect(find.byType(GlassContainer), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(GlassContainer), findsNWidgets(2));
        expect(find.byType(BackdropFilter), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: NovaBankApp(theme: disabledBlurTheme),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.text('Retry'), findsOneWidget);

        controlledAuth.getCurrentUserResult = const Success<User?>(null);
        controlledAuth.hasRegisteredUsersResult = const Success<bool>(false);
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
      },
    );
  });

  group('RegisterScreen Riverpod migration', () {
    testWidgets(
      'invalid fields show validation SnackBar and do not call register',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const MaterialApp(home: RegisterScreen()),
          ),
        );

        await tester.tap(find.text('Create Account'));
        await tester.pump();

        expect(find.text('Email cannot be empty'), findsOneWidget);
        expect(controlledAuth.registerCalls, 0);

        ScaffoldMessenger.of(
          tester.element(find.byType(RegisterScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), '123');
        await tester.tap(find.text('Create Account'));
        await tester.pump();

        expect(
          find.text('Password must be at least 6 characters'),
          findsOneWidget,
        );
        expect(controlledAuth.registerCalls, 0);
      },
    );

    testWidgets(
      'successful registration navigates to DashboardScreen and loads initial account',
      (WidgetTester tester) async {
        await initTestBackend();
        await tester.pumpWidget(buildAppWithApi(home: const RegisterScreen()));

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.text('Create Account'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);
        expect(find.text('Account ID: NB-200001'), findsOneWidget);
      },
    );

    testWidgets(
      'duplicate email displays error SnackBar and stays on RegisterScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(buildAppWithApi(home: const RegisterScreen()));

        await tester.enterText(
          find.byType(TextField).at(0),
          'ALICE@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.text('Create Account'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        expect(find.text('Email already exists'), findsOneWidget);
        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'repeated submissions while register is in flight do not create duplicate calls',
      (WidgetTester tester) async {
        await initTestBackend();
        final completer = Completer<Result<RegistrationResult>>();
        final controlledAuth = _ControlledAuthRepository()
          ..pendingRegister = completer;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedNoUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.registerPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');

        await tester.tap(find.text('Create Account'));
        await tester.pump();
        await tester.tap(find.text('Create Account'));
        await tester.pump();

        expect(controlledAuth.registerCalls, 1);

        completer.complete(
          const Failure<RegistrationResult>(
            ConflictFailure(resource: 'user', code: 'duplicate_email'),
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'toggles password visibility, configures TextInputAction, shows loading state, and navigates to LoginScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        final completer = Completer<Result<RegistrationResult>>();
        final controlledAuth = _ControlledAuthRepository()
          ..pendingRegister = completer;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedNoUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.registerPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        final usernameField = tester.widget<TextField>(
          find.byType(TextField).at(0),
        );
        final passwordField = tester.widget<TextField>(
          find.byType(TextField).at(1),
        );
        expect(usernameField.textInputAction, TextInputAction.next);
        expect(passwordField.textInputAction, TextInputAction.done);
        expect(passwordField.obscureText, isTrue);

        await tester.tap(find.byIcon(Icons.visibility_outlined));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
          isFalse,
        );
        expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.text('Create Account'));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Create Account'),
              )
              .onPressed,
          isNull,
        );

        completer.complete(
          const Failure<RegistrationResult>(
            ConflictFailure(resource: 'user', code: 'duplicate_email'),
          ),
        );
        await tester.pumpAndSettle();

        ScaffoldMessenger.of(
          tester.element(find.byType(RegisterScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        final footerButton = find.byType(TextButton);
        await tester.ensureVisible(footerButton);
        await tester.tap(footerButton);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(RegisterScreen), findsNothing);
      },
    );

    testWidgets(
      'RegistrationConfirmationRequired shows confirmation message, stays off DashboardScreen, and allows navigating to LoginScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        final controlledAuth = _ControlledAuthRepository()
          ..registerResult = const Success<RegistrationResult>(
            RegistrationConfirmationRequired(email: 'alice@example.com'),
          );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
              initialAuthNavigationStatusProvider.overrideWithValue(
                AuthNavigationStatus.unauthenticatedNoUsers,
              ),
              appRouterInitialLocationProvider.overrideWithValue(
                AppRoutes.registerPath,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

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
        expect(find.byType(DashboardScreen), findsNothing);
        expect(find.byType(RegisterScreen), findsOneWidget);

        ScaffoldMessenger.of(
          tester.element(find.byType(RegisterScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        final footerButton = find.byType(TextButton);
        await tester.ensureVisible(footerButton);
        await tester.tap(footerButton);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'renders without overflow at 320px width, 480x320 landscape, and 2.0x text scale',
      (WidgetTester tester) async {
        await initTestBackend();

        for (final size in <Size>[const Size(320, 640), const Size(480, 320)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [mockBankingApiProvider.overrideWithValue(api)],
              child: MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2.0),
                  ),
                  child: const RegisterScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Nova Bank'), findsOneWidget);
          expect(
            find.widgetWithText(ElevatedButton, 'Create Account'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'integrates AmbientBackground and GlassContainer and scrolls with keyboard on short screen',
      (WidgetTester tester) async {
        await initTestBackend();
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.physicalSize = const Size(480, 320);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(480, 320),
                  viewInsets: EdgeInsets.only(bottom: 180),
                ),
                child: RegisterScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AmbientBackground), findsOneWidget);
        expect(find.byType(GlassContainer), findsNWidgets(2));
        expect(find.byType(BackdropFilter), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Create Account'),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: disabledBlurTheme,
              home: const RegisterScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(GlassContainer), findsNWidgets(2));
      },
    );
  });

  group('LoginScreen Riverpod migration', () {
    testWidgets('successful login navigates to DashboardScreen', (
      WidgetTester tester,
    ) async {
      await initTestBackend();
      await api.register(email: 'alice@example.com', password: 'secret123');
      await api.logout();

      await tester.pumpWidget(buildAppWithApi(home: const LoginScreen()));

      await tester.enterText(find.byType(TextField).at(0), 'alice@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'secret123');
      await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
      await tester.pumpAndSettle();

      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.text('USD 5000.00'), findsOneWidget);
    });

    testWidgets(
      'invalid credentials display generic error and stay on LoginScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');
        await api.logout();

        await tester.pumpWidget(buildAppWithApi(home: const LoginScreen()));

        await tester.enterText(
          find.byType(TextField).at(0),
          'unknown@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'wrongpass');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
        await tester.pumpAndSettle();

        expect(find.text('Invalid email or password'), findsOneWidget);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
      },
    );

    testWidgets(
      'repeated submissions while login is in flight do not trigger duplicate login calls',
      (WidgetTester tester) async {
        await initTestBackend();
        final completer = Completer<Result<User>>();
        final controlledAuth = _ControlledAuthRepository()
          ..pendingLogin = completer;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
            ],
            child: const MaterialApp(home: LoginScreen()),
          ),
        );

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');

        final loginButton = find.widgetWithText(ElevatedButton, 'Login');
        await tester.tap(loginButton);
        await tester.pump();
        await tester.tap(loginButton);
        await tester.pump();

        expect(controlledAuth.loginCalls, 1);

        completer.complete(
          const Failure<User>(
            UnauthenticatedFailure(code: 'invalid_credentials'),
          ),
        );
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'toggles password visibility, configures TextInputAction, shows loading state, and navigates to RegisterScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        final completer = Completer<Result<User>>();
        final controlledAuth = _ControlledAuthRepository()
          ..pendingLogin = completer;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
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

        final usernameField = tester.widget<TextField>(
          find.byType(TextField).at(0),
        );
        final passwordField = tester.widget<TextField>(
          find.byType(TextField).at(1),
        );
        expect(usernameField.textInputAction, TextInputAction.next);
        expect(passwordField.textInputAction, TextInputAction.done);
        expect(passwordField.obscureText, isTrue);

        await tester.tap(find.byIcon(Icons.visibility_outlined));
        await tester.pump();
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).obscureText,
          isFalse,
        );
        expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Login'));
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(
          tester
              .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Login'),
              )
              .onPressed,
          isNull,
        );

        completer.complete(
          const Failure<User>(
            UnauthenticatedFailure(code: 'invalid_credentials'),
          ),
        );
        await tester.pumpAndSettle();

        ScaffoldMessenger.of(
          tester.element(find.byType(LoginScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        final footerButton = find.byType(TextButton);
        await tester.ensureVisible(footerButton);
        await tester.tap(footerButton);
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
      },
    );

    testWidgets(
      'renders without overflow at 320px width, 480x320 landscape, and 2.0x text scale',
      (WidgetTester tester) async {
        await initTestBackend();

        for (final size in <Size>[const Size(320, 640), const Size(480, 320)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          await tester.pumpWidget(
            ProviderScope(
              overrides: [mockBankingApiProvider.overrideWithValue(api)],
              child: MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2.0),
                  ),
                  child: const LoginScreen(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('Nova Bank'), findsOneWidget);
          expect(find.widgetWithText(ElevatedButton, 'Login'), findsOneWidget);
          expect(tester.takeException(), isNull);
        }

        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      },
    );

    testWidgets(
      'integrates AmbientBackground and GlassContainer and scrolls with keyboard on short screen',
      (WidgetTester tester) async {
        await initTestBackend();
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.view.physicalSize = const Size(480, 320);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MediaQuery(
                data: MediaQueryData(
                  size: Size(480, 320),
                  viewInsets: EdgeInsets.only(bottom: 180),
                ),
                child: LoginScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AmbientBackground), findsOneWidget);
        expect(find.byType(GlassContainer), findsNWidgets(2));
        expect(find.byType(BackdropFilter), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.ensureVisible(
          find.widgetWithText(ElevatedButton, 'Login'),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: disabledBlurTheme,
              home: const LoginScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(BackdropFilter), findsNothing);
        expect(find.byType(GlassContainer), findsNWidgets(2));
      },
    );
  });

  group('DashboardScreen Riverpod migration', () {
    testWidgets(
      'loads account, performs deposit, withdraw, transfer, orders transactions newest-first, and logs out',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        await tester.pumpWidget(buildAppWithApi(home: const DashboardScreen()));
        await tester.pumpAndSettle();

        // 1. Initial account and empty transaction history.
        expect(find.text('USD 5000.00'), findsOneWidget);
        expect(find.text('Account ID: NB-200001'), findsOneWidget);
        expect(find.text('No transactions yet'), findsOneWidget);

        // 2. Deposit updates balance and transaction history.
        currentUtcTime = DateTime.utc(2026, 11, 19, 12, 1);
        await tester.tap(find.text('Deposit').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '250.50');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('USD 5250.50'), findsOneWidget);
        expect(find.text('+USD 250.50'), findsOneWidget);

        // 3. Withdrawal updates balance and transaction history.
        currentUtcTime = DateTime.utc(2026, 11, 19, 12, 2);
        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '150.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('USD 5100.50'), findsOneWidget);
        expect(find.text('-USD 150.00'), findsOneWidget);

        // 4. Insufficient funds withdrawal displays error, keeps dialog open with input preserved, and can be cancelled.
        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '99999.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('Insufficient balance'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('99999.00'), findsOneWidget);
        expect(find.text('USD 5100.50'), findsOneWidget);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);

        ScaffoldMessenger.of(
          tester.element(find.byType(DashboardScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // 5. Invalid recipient transfer displays error, keeps dialog open with both inputs preserved, and succeeds when corrected in place.
        await tester.tap(find.text('Transfer').first);
        await tester.pumpAndSettle();

        final transferFields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(transferFields.at(0), 'NB-999999');
        await tester.enterText(transferFields.at(1), '100.00');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(find.text('Recipient account not found'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('NB-999999'), findsOneWidget);
        expect(find.text('100.00'), findsOneWidget);
        expect(find.text('USD 5100.50'), findsOneWidget);

        ScaffoldMessenger.of(
          tester.element(find.byType(DashboardScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // 6. Correct recipient and amount in the still-open Transfer dialog and submit to update sender and recipient balances.
        currentUtcTime = DateTime.utc(2026, 11, 19, 12, 3);
        await tester.enterText(transferFields.at(0), 'NB-100001');
        await tester.enterText(transferFields.at(1), '400.50');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('USD 4700.00'), findsOneWidget);
        expect(find.text('To NB-100001'), findsOneWidget);
        expect(find.text('-USD 400.50'), findsOneWidget);

        final rawState = await store.readState();
        final demoAccount =
            (rawState['accounts'] as Map<String, dynamic>)['NB-100001']
                as Map<String, dynamic>;
        expect(demoAccount['balanceMinorUnits'], 140050);

        // 7. Transactions appear newest-first (Transfer at top, then Withdraw, then Deposit).
        final dashboardScrollable = find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        );
        await tester.scrollUntilVisible(
          find.text('-USD 150.00'),
          100,
          scrollable: dashboardScrollable,
          maxScrolls: 10,
        );
        await tester.pumpAndSettle();

        final transferPos = tester.getTopLeft(find.text('To NB-100001'));
        final withdrawPos = tester.getTopLeft(find.text('-USD 150.00'));
        expect(transferPos.dy, lessThan(withdrawPos.dy));

        final txResult = await api.getTransactions(accountId: 'NB-200001');
        final txAmounts = txResult.valueOrNull!
            .map((tx) => tx.amount.toString())
            .toList();
        expect(txAmounts, <String>['USD 400.50', 'USD 150.00', 'USD 250.50']);

        await tester.scrollUntilVisible(
          find.text('+USD 250.50'),
          150,
          scrollable: dashboardScrollable,
          maxScrolls: 10,
        );
        await tester.pumpAndSettle();
        expect(find.text('+USD 250.50'), findsOneWidget);

        // 8. Logout clears session and navigates to LoginScreen.
        await tester.scrollUntilVisible(
          find.byIcon(Icons.logout),
          -150,
          scrollable: dashboardScrollable,
          maxScrolls: 10,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.logout));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect((await api.getCurrentUser()).valueOrNull, isNull);
      },
    );

    testWidgets(
      'initial dashboard account loading returning UnauthenticatedFailure redirects to LoginScreen and shows session-expiration message',
      (WidgetTester tester) async {
        await initTestBackend();
        final observer = _LoginRouteNavigationCounterObserver();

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
              appRouterObserversProvider.overrideWithValue([observer]),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(
          find.text('Session expired. Please log in again.'),
          findsOneWidget,
        );
        expect(observer.loginNavigationCount, 1);
      },
    );

    testWidgets(
      'dashboard mutation returning UnauthenticatedFailure dismisses dialog, shows session-expiration message, and redirects to LoginScreen',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        final observer = _LoginRouteNavigationCounterObserver();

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
              appRouterObserversProvider.overrideWithValue([observer]),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);

        // Open Deposit dialog while authenticated, then expire session before confirming.
        await tester.tap(find.text('Deposit').first);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);

        await api.logout();

        await tester.enterText(find.byType(TextField), '100.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(
          find.text('Session expired. Please log in again.'),
          findsOneWidget,
        );
        expect(observer.loginNavigationCount, 1);
      },
    );

    testWidgets(
      'duplicate session-expiration and concurrent logout perform navigation to LoginScreen only once',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final logoutCompleter = Completer<Result<void>>();
        final controlledAuth = _ControlledAuthRepository()
          ..pendingLogout = logoutCompleter;
        final observer = _LoginRouteNavigationCounterObserver();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              authRepositoryProvider.overrideWithValue(controlledAuth),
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

        // Start an in-flight logout request.
        await tester.tap(find.byIcon(Icons.logout));
        await tester.pump();
        expect(controlledAuth.logoutCalls, 1);

        // Expire the backend session and trigger a mutation that fails with UnauthenticatedFailure.
        await api.logout();
        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '50.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(observer.loginNavigationCount, 1);

        // Complete the earlier in-flight logout and confirm no duplicate LoginScreen route is pushed.
        logoutCompleter.complete(Result.voidSuccess);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(observer.loginNavigationCount, 1);
      },
    );

    testWidgets(
      'insufficient funds withdrawal keeps dialog open with entered amount preserved and succeeds after in-place edit',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        await tester.pumpWidget(buildAppWithApi(home: const DashboardScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '99999.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('Insufficient balance'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('99999.00'), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);

        // Edit the amount in the same open dialog and submit again.
        await tester.enterText(find.byType(TextField), '300.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('USD 4700.00'), findsOneWidget);
        expect(find.text('-USD 300.00'), findsOneWidget);
      },
    );

    testWidgets(
      'invalid recipient and self-transfer keep Transfer dialog open with inputs preserved and succeed after in-place correction',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        await tester.pumpWidget(buildAppWithApi(home: const DashboardScreen()));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Transfer').first);
        await tester.pumpAndSettle();

        final transferFields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );

        // 1. Invalid recipient keeps dialog open and preserves both fields.
        await tester.enterText(transferFields.at(0), 'NB-999999');
        await tester.enterText(transferFields.at(1), '100.00');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(find.text('Recipient account not found'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('NB-999999'), findsOneWidget);
        expect(find.text('100.00'), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);

        ScaffoldMessenger.of(
          tester.element(find.byType(DashboardScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // 2. Self-transfer keeps the same dialog open and preserves both fields.
        await tester.enterText(transferFields.at(0), 'NB-200001');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(
          find.text('Cannot transfer to the same account'),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('NB-200001'), findsOneWidget);
        expect(find.text('100.00'), findsOneWidget);
        expect(find.text('USD 5000.00'), findsOneWidget);

        ScaffoldMessenger.of(
          tester.element(find.byType(DashboardScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // 3. Correct recipient ID to NB-100001 in the still-open dialog and submit.
        await tester.enterText(transferFields.at(0), 'NB-100001');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('USD 4900.00'), findsOneWidget);
        expect(find.text('To NB-100001'), findsOneWidget);
        expect(find.text('-USD 100.00'), findsOneWidget);
      },
    );

    testWidgets(
      'recoverable withdrawal failure does not reload account or transactions while dialog remains open',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '99999.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.withdrawCalls, 1);
        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);
        expect(find.text('Insufficient balance'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets(
      'recoverable transfer failure does not reload account or transactions while dialog remains open',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        await tester.tap(find.text('Transfer').first);
        await tester.pumpAndSettle();

        final transferFields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(transferFields.at(0), 'NB-999999');
        await tester.enterText(transferFields.at(1), '100.00');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.transferCalls, 1);
        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);
        expect(find.text('Recipient account not found'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    );

    testWidgets(
      'successful withdrawal triggers exactly one account and transaction reload and displays updated dashboard data',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '250.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.withdrawCalls, 1);
        expect(countingAccountRepo.getCurrentAccountCalls, 2);
        expect(countingTransactionRepo.getTransactionsCalls, 2);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('USD 4750.00'), findsOneWidget);
        expect(find.text('-USD 250.00'), findsOneWidget);
      },
    );

    testWidgets(
      'unauthenticated mutation failure does not reload account or transactions and redirects to LoginScreen once',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );
        final observer = _LoginRouteNavigationCounterObserver();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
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

        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        countingAccountRepo.nextWithdrawOverride = const Failure<BankAccount>(
          UnauthenticatedFailure(code: 'session_required'),
        );

        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), '100.00');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.withdrawCalls, 1);
        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(DashboardScreen), findsNothing);
        expect(observer.loginNavigationCount, 1);
      },
    );

    testWidgets(
      'scrolls cleanly on 480x320 landscape viewport and renders transaction timestamps',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await api.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
        );
        await api.withdraw(
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        );
        await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: Money.fromMinorUnits(2500, currencyCode: 'USD'),
        );

        tester.view.physicalSize = const Size(480, 320);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Nova Bank'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('+USD 100.00'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(find.text('+USD 100.00'), findsOneWidget);
        expect(
          find.textContaining(RegExp(r'\d{4}-\d{2}-\d{2} • \d{2}:\d{2}')),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('renders without overflow at 320px width and 2.0x text scale', (
      WidgetTester tester,
    ) async {
      await initTestBackend();
      await api.register(username: 'Alice', password: 'secret123');
      await api.deposit(
        amount: Money.fromMinorUnits(25000, currencyCode: 'USD'),
      );

      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
          child: const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 640),
                textScaler: TextScaler.linear(2.0),
              ),
              child: DashboardScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Nova Bank'), findsOneWidget);
      expect(find.text('USD 5250.00'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('+USD 250.00'),
        150,
        scrollable: find.descendant(
          of: find.byType(CustomScrollView),
          matching: find.byType(Scrollable),
        ),
        maxScrolls: 10,
      );
      await tester.pumpAndSettle();

      expect(find.text('+USD 250.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'dialogs use decimal keyboard for amounts, text keyboard for recipient, and handle constrained height at 2.0x text scale',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        tester.view.physicalSize = const Size(480, 320);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(480, 320),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: DashboardScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Deposit'),
          100,
          scrollable: find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
          maxScrolls: 10,
        );
        await tester.pumpAndSettle();

        // Deposit dialog: decimal keyboard + no overflow.
        await tester.tap(find.text('Deposit'));
        await tester.pumpAndSettle();
        final depositField = tester.widget<TextField>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
        );
        expect(
          depositField.keyboardType,
          const TextInputType.numberWithOptions(decimal: true),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Withdraw dialog: decimal keyboard + no overflow.
        await tester.tap(find.text('Withdraw'));
        await tester.pumpAndSettle();
        final withdrawField = tester.widget<TextField>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
        );
        expect(
          withdrawField.keyboardType,
          const TextInputType.numberWithOptions(decimal: true),
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Transfer dialog: text keyboard for recipient ID, decimal for amount.
        await tester.tap(find.text('Transfer'));
        await tester.pumpAndSettle();
        final transferFields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        expect(transferFields, findsNWidgets(2));
        final recipientField = tester.widget<TextField>(transferFields.at(0));
        final transferAmountField = tester.widget<TextField>(
          transferFields.at(1),
        );
        expect(recipientField.keyboardType, TextInputType.text);
        expect(
          transferAmountField.keyboardType,
          const TextInputType.numberWithOptions(decimal: true),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'dialogs show loading feedback and disable submit while operation is in flight',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final completer = Completer<Result<BankAccount>>();
        final slowRepo = _ControlledSubmissionAccountRepository(
          MockAccountRepository(api: api),
          depositCompleter: completer,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(slowRepo),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Deposit'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          '50.00',
        );
        await tester.tap(find.text('Confirm'));
        await tester.pump();

        expect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        final confirmButton = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Confirm'),
        );
        expect(confirmButton.onPressed, isNull);

        // Tapping again while in flight does not trigger a second call.
        await tester.tap(find.text('Confirm'));
        await tester.pump();
        expect(slowRepo.depositCalls, 1);

        completer.complete(const Failure<BankAccount>(UnexpectedFailure()));
        await tester.pumpAndSettle();

        // Dialog stays open and re-enables Confirm after failure.
        expect(find.byType(AlertDialog), findsOneWidget);
        final reEnabledButton = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Confirm'),
        );
        expect(reEnabledButton.onPressed, isNotNull);
      },
    );
    testWidgets(
      'empty transactions state displays receipt icon and No transactions yet',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        tester.view.physicalSize = const Size(430, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.receipt_long_outlined), findsOneWidget);
        expect(find.text('No transactions yet'), findsOneWidget);
      },
    );

    testWidgets(
      'app shell defaults to Home, switches to Activity and Account with real data, and preserves Home scroll state',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await api.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
        );
        await api.withdraw(
          amount: Money.fromMinorUnits(5000, currencyCode: 'USD'),
        );
        final currentUser = (await api.getCurrentUser()).valueOrNull!;

        tester.view.physicalSize = const Size(430, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          0,
        );
        expect(find.text('Recent Transactions'), findsOneWidget);

        // Scroll Home down and verify offset is preserved across tab switches.
        final homeScrollable = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        homeScrollable.position.jumpTo(120);
        await tester.pump();
        expect(homeScrollable.position.pixels, 120);

        // Switch to Activity tab.
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          1,
        );
        expect(find.text('Transaction history'), findsOneWidget);
        expect(find.text('-USD 50.00'), findsOneWidget);
        expect(find.text('+USD 100.00'), findsOneWidget);

        // Switch to Account tab.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();

        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          2,
        );
        expect(find.text('Account Details'), findsOneWidget);
        expect(find.text('NB-200001'), findsOneWidget);
        expect(find.text(currentUser.id), findsOneWidget);
        expect(find.text('USD'), findsOneWidget);
        expect(find.text('USD 5050.00'), findsOneWidget);

        // Switch back to Home and verify scroll state was preserved.
        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(homeScrollable.position.pixels, 120);
      },
    );

    testWidgets('logout works from Activity and Account tabs', (
      WidgetTester tester,
    ) async {
      for (final tabLabel in <String>['Activity', 'Account']) {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey<String>('logout-$tabLabel'),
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

        await tester.tap(find.text(tabLabel));
        await tester.pumpAndSettle();

        await tester.tap(find.byIcon(Icons.logout));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect((await api.getCurrentUser()).valueOrNull, isNull);
      }
    });

    testWidgets(
      'app shell renders Home, Activity, and Account without overflow at 320px width and 2.0x text scale',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await api.deposit(
          amount: Money.fromMinorUnits(10000, currencyCode: 'USD'),
        );

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: const MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2.0),
                ),
                child: DashboardScreen(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final tabLabel in <String>['Activity', 'Account', 'Home']) {
          await tester.tap(find.text(tabLabel));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets(
      'preserves Activity scroll position and makes zero duplicate repository calls across tab switches',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        for (var i = 1; i <= 8; i++) {
          await api.deposit(
            amount: Money.fromMinorUnits(1000 * i, currencyCode: 'USD'),
          );
        }

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        // Home -> Activity -> Account -> Home -> Activity
        for (final tabLabel in <String>[
          'Activity',
          'Account',
          'Home',
          'Activity',
        ]) {
          await tester.tap(find.text(tabLabel));
          await tester.pumpAndSettle();
          expect(countingAccountRepo.getCurrentAccountCalls, 1);
          expect(countingTransactionRepo.getTransactionsCalls, 1);
        }

        final activityScrollableFinder = find.descendant(
          of: find.byType(ActivityTabView),
          matching: find.byType(Scrollable),
        );
        await tester.drag(activityScrollableFinder, const Offset(0, -250));
        await tester.pumpAndSettle();

        final activityScrollState = tester.state<ScrollableState>(
          activityScrollableFinder,
        );
        final scrolledOffset = activityScrollState.position.pixels;
        expect(scrolledOffset, greaterThan(0));

        // Switch to Account and back to Activity.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();

        expect(activityScrollState.position.pixels, scrolledOffset);
        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);
      },
    );

    testWidgets(
      'successful deposit from Home propagates to Activity and Account without extra tab-switch reads',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        );
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('USD 5000.00'), findsOneWidget);
        expect(countingAccountRepo.getCurrentAccountCalls, 1);
        expect(countingTransactionRepo.getTransactionsCalls, 1);

        await tester.tap(find.text('Deposit'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          '250.50',
        );
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(find.text('USD 5250.50'), findsOneWidget);
        expect(countingAccountRepo.getCurrentAccountCalls, 2);
        expect(countingTransactionRepo.getTransactionsCalls, 2);

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(find.text('+USD 250.50'), findsOneWidget);
        expect(countingAccountRepo.getCurrentAccountCalls, 2);
        expect(countingTransactionRepo.getTransactionsCalls, 2);

        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(find.text('USD 5250.50'), findsOneWidget);
        expect(countingAccountRepo.getCurrentAccountCalls, 2);
        expect(countingTransactionRepo.getTransactionsCalls, 2);

        await tester.tap(find.text('Home'));
        await tester.pumpAndSettle();
        expect(countingAccountRepo.getCurrentAccountCalls, 2);
        expect(countingTransactionRepo.getTransactionsCalls, 2);
      },
    );

    testWidgets(
      'session expiration while viewing Activity or Account redirects to LoginScreen once',
      (WidgetTester tester) async {
        for (final entry in <({String label, int index})>[
          (label: 'Activity', index: 1),
          (label: 'Account', index: 2),
        ]) {
          await initTestBackend();
          final completer = Completer<Result<BankAccount?>>();
          final countingAccountRepo = _CountingAccountRepository(
            MockAccountRepository(api: api),
          )..pendingGetCurrentAccount = completer;
          final observer = _LoginRouteNavigationCounterObserver();

          tester.view.physicalSize = const Size(430, 800);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<String>('session-${entry.label}'),
              overrides: [
                mockBankingApiProvider.overrideWithValue(api),
                accountRepositoryProvider.overrideWithValue(
                  countingAccountRepo,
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
          await tester.pump();

          await tester.tap(find.text(entry.label));
          await tester.pump();
          expect(
            tester
                .widget<NavigationBar>(find.byType(NavigationBar))
                .selectedIndex,
            entry.index,
          );

          completer.complete(
            const Failure<BankAccount?>(
              UnauthenticatedFailure(code: 'session_required'),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(LoginScreen), findsOneWidget);
          expect(find.byType(DashboardScreen), findsNothing);
          expect(observer.loginNavigationCount, 1);

          await tester.pump(const Duration(milliseconds: 100));
          await tester.pumpAndSettle();
          expect(observer.loginNavigationCount, 1);
        }
      },
    );

    testWidgets(
      'integrates AmbientBackground and BalanceHeroCard blur toggle without blur on Activity or Account',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(username: 'dashglassuser', password: 'secret123');

        tester.view.physicalSize = const Size(430, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AmbientBackground), findsOneWidget);
        expect(find.byType(NavigationBar), findsOneWidget);
        // Home has exactly 1 BackdropFilter (inside BalanceHeroCard)
        expect(find.byType(BackdropFilter), findsOneWidget);

        // Switch to Activity: IndexedStack keeps Home offstage, so check visible ActivityTabView has 0 BackdropFilters
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(ActivityTabView),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );

        // Switch to Account: AccountTabView has 1 BackdropFilter (Account Details card)
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byType(AccountTabView),
            matching: find.byType(BackdropFilter),
          ),
          findsOneWidget,
        );

        // Verify NavigationBar itself uses no BackdropFilter
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.byType(BackdropFilter),
          ),
          findsNothing,
        );

        // Verify blur-disabled theme renders 0 BackdropFilters across the entire Dashboard
        final disabledBlurTheme = AppTheme.darkTheme.copyWith(
          extensions: const <ThemeExtension<dynamic>>[
            AppGlassTheme(enableBlur: false),
          ],
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [mockBankingApiProvider.overrideWithValue(api)],
            child: MaterialApp(
              theme: disabledBlurTheme,
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(AmbientBackground), findsOneWidget);
        expect(find.byType(BackdropFilter), findsNothing);
      },
    );

    testWidgets(
      'deposit dialog passes a non-empty idempotencyKey and reuses it on retry',
      (WidgetTester tester) async {
        await initTestBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        final countingAccountRepo = _CountingAccountRepository(
          MockAccountRepository(api: api),
        )..nextDepositOverride = const Failure<BankAccount>(NetworkFailure());
        final countingTransactionRepo = _CountingTransactionRepository(
          MockTransactionRepository(api: api),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              accountRepositoryProvider.overrideWithValue(countingAccountRepo),
              transactionRepositoryProvider.overrideWithValue(
                countingTransactionRepo,
              ),
            ],
            child: const MaterialApp(home: DashboardScreen()),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Deposit').first);
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          ),
          '150.00',
        );

        // First submission fails with NetworkFailure.
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.depositCalls, 1);
        expect(countingAccountRepo.depositIdempotencyKeys, hasLength(1));
        final firstKey = countingAccountRepo.depositIdempotencyKeys.first;
        expect(firstKey, isNotEmpty);
        expect(
          find.text(BankingFailureMessageMapper.networkErrorMessage),
          findsOneWidget,
        );
        expect(find.byType(AlertDialog), findsOneWidget);

        // Retrying the same dialog submission reuses the exact same idempotency key.
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(countingAccountRepo.depositCalls, 2);
        expect(countingAccountRepo.depositIdempotencyKeys, hasLength(2));
        expect(countingAccountRepo.depositIdempotencyKeys[1], firstKey);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('USD 5150.00'), findsOneWidget);
      },
    );
  });
}

class _ControlledSubmissionAccountRepository implements AccountRepository {
  final AccountRepository _delegate;
  final Completer<Result<BankAccount>> depositCompleter;
  int depositCalls = 0;

  _ControlledSubmissionAccountRepository(
    this._delegate, {
    required this.depositCompleter,
  });

  @override
  Future<Result<bool>> isCurrentUserAdmin() => _delegate.isCurrentUserAdmin();

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) => _delegate.adminDeposit(
    targetAccountNumber: targetAccountNumber,
    amount: amount,
    idempotencyKey: idempotencyKey,
    description: description,
  );

  @override
  Future<Result<List<BankAccount>>> getAccounts() => _delegate.getAccounts();

  @override
  Future<Result<BankAccount>> getAccountById({required String accountId}) =>
      _delegate.getAccountById(accountId: accountId);

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) => _delegate.provisionPrimaryAccount(currencyCode: currencyCode);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() =>
      _delegate.getCurrentAccount();

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) {
    depositCalls += 1;
    return depositCompleter.future;
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) => _delegate.withdraw(amount: amount, idempotencyKey: idempotencyKey);

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) => _delegate.transfer(
    recipientAccountId: recipientAccountId,
    amount: amount,
    idempotencyKey: idempotencyKey,
  );
}
