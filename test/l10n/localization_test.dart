import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/locale_provider.dart';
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
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/auth/register_screen.dart';
import 'package:bank_systm/presentation/screens/home/account_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/screens/not_found/route_not_found_screen.dart';
import 'package:bank_systm/presentation/screens/splash/splash_screen.dart';
import 'package:bank_systm/presentation/utils/banking_failure_message_mapper.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  Result<User?> currentUserResult;
  Result<RegistrationResult> registerResult;
  int logoutCalls = 0;

  _RemoteStubAuthRepository({
    this.currentUserResult = const Success<User?>(null),
    this.registerResult = const Failure<RegistrationResult>(
      UnexpectedFailure(),
    ),
  });

  @override
  Future<Result<User?>> getCurrentUser() async => currentUserResult;

  @override
  Future<Result<bool>> hasRegisteredUsers() async => const Success<bool>(true);

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) async => const Failure<User>(UnexpectedFailure());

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
  }) async => registerResult;
}

class _RemoteStubAccountRepository implements AccountRepository {
  final BankAccount? account;

  const _RemoteStubAccountRepository({this.account});

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async =>
      Success<BankAccount?>(account);

  @override
  Future<Result<List<BankAccount>>> getAccounts() async =>
      Success<List<BankAccount>>(
        account == null ? const <BankAccount>[] : <BankAccount>[account!],
      );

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

class _RemoteStubTransactionRepository implements TransactionRepository {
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
  const boxName = 'test_localization_box';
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
    final now = DateTime.utc(2026, 11, 29, 12, 0);
    var accountSeq = 200001;
    var entitySeq = 0;
    api = MockBankingApi(
      store: store,
      clock: () => now,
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

  group('Phase 02 Localization (English + Arabic)', () {
    testWidgets(
      '1. English locale renders expected English strings and LTR directionality',
      (tester) async {
        await initMockBackend();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.english,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.text('Checking session...'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(SplashScreen))),
          TextDirection.ltr,
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.text('Create your account'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(RegisterScreen))),
          TextDirection.ltr,
        );

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.text('Create Account'));
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('Welcome back'), findsOneWidget);
        expect(find.text('Current Balance'), findsOneWidget);
        expect(find.text('Deposit'), findsOneWidget);
        expect(find.text('Withdraw'), findsOneWidget);
        expect(find.text('Transfer'), findsOneWidget);
        expect(find.text('Home'), findsOneWidget);
        expect(find.text('Activity'), findsOneWidget);
        expect(find.text('Account'), findsOneWidget);
      },
    );

    testWidgets(
      '2. Arabic locale renders expected Arabic strings and RTL directionality',
      (tester) async {
        await initMockBackend();

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('ar-boot'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.arabic,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        expect(find.byType(SplashScreen), findsOneWidget);
        expect(find.text('جاري التحقق من الجلسة...'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(SplashScreen))),
          TextDirection.rtl,
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);
        expect(find.text('أنشئ حسابك'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(RegisterScreen))),
          TextDirection.rtl,
        );

        await tester.tap(find.byType(TextButton));
        await tester.pumpAndSettle();
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('سجّل الدخول إلى حسابك'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(LoginScreen))),
          TextDirection.rtl,
        );

        // Authenticated Dashboard in Arabic RTL.
        await api.register(email: 'alice@example.com', password: 'secret123');
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('ar-dashboard'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.arabic,
              ),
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
        expect(
          Directionality.of(tester.element(find.byType(DashboardScreen))),
          TextDirection.rtl,
        );
        expect(find.text('مرحباً بعودتك'), findsOneWidget);
        expect(find.text('الرصيد الحالي'), findsOneWidget);
        expect(find.text('إيداع'), findsOneWidget);
        expect(find.text('سحب'), findsOneWidget);
        expect(find.text('تحويل'), findsOneWidget);
        expect(find.text('الرئيسية'), findsOneWidget);
        expect(find.text('النشاط'), findsOneWidget);
        expect(find.text('الحساب'), findsOneWidget);

        // Unknown route in Arabic RTL.
        GoRouter.of(
          tester.element(find.byType(DashboardScreen)),
        ).go('/missing-ar');
        await tester.pumpAndSettle();
        expect(find.byType(RouteNotFoundScreen), findsOneWidget);
        expect(find.text('الصفحة غير موجودة'), findsOneWidget);
        expect(find.text('لا يوجد مسار لـ "/missing-ar".'), findsOneWidget);
        expect(find.text('العودة إلى Nova Bank'), findsOneWidget);
      },
    );

    testWidgets(
      '3. Account language selector updates visible UI and directionality live without recreating GoRouter',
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

        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(find.text('Account Details'), findsOneWidget);
        expect(find.text('Language'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(AccountTabView))),
          TextDirection.ltr,
        );

        final routerBefore = GoRouter.of(
          tester.element(find.byType(DashboardScreen)),
        );

        await tester.tap(find.text('العربية'));
        await tester.pumpAndSettle();

        final routerAfter = GoRouter.of(
          tester.element(find.byType(DashboardScreen)),
        );
        expect(identical(routerBefore, routerAfter), isTrue);
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.text('تفاصيل الحساب'), findsOneWidget);
        expect(find.text('اللغة'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(AccountTabView))),
          TextDirection.rtl,
        );

        // Switch back to English live.
        await tester.tap(find.text('English'));
        await tester.pumpAndSettle();

        expect(find.text('Account Details'), findsOneWidget);
        expect(
          Directionality.of(tester.element(find.byType(AccountTabView))),
          TextDirection.ltr,
        );
      },
    );

    testWidgets(
      '4. Selected locale persists via SharedPreferences and is restored on subsequent app launch',
      (tester) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final prefs = await SharedPreferences.getInstance();
        final storage = SharedPreferencesLocaleStorage(prefs);

        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        final initialLocale = await loadSavedLocale(storage);
        expect(initialLocale, AppSupportedLocales.english);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('persist-session-1'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              localePreferencesStorageProvider.overrideWithValue(storage),
              initialLocaleProvider.overrideWithValue(initialLocale),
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

        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('العربية'));
        await tester.pumpAndSettle();

        expect(prefs.getString(SharedPreferencesLocaleStorage.localeKey), 'ar');

        // Simulate full app restart with fresh ProviderScope reading saved locale.
        final restoredStorage = SharedPreferencesLocaleStorage(
          await SharedPreferences.getInstance(),
        );
        final restoredLocale = await loadSavedLocale(restoredStorage);
        expect(restoredLocale, AppSupportedLocales.arabic);

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('persist-session-2'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              localePreferencesStorageProvider.overrideWithValue(
                restoredStorage,
              ),
              initialLocaleProvider.overrideWithValue(restoredLocale),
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

        expect(
          Directionality.of(tester.element(find.byType(DashboardScreen))),
          TextDirection.rtl,
        );
        expect(find.text('الرصيد الحالي'), findsOneWidget);

        // Unsupported stored locale falls back cleanly to English.
        await prefs.setString(SharedPreferencesLocaleStorage.localeKey, 'fr');
        expect(
          await loadSavedLocale(SharedPreferencesLocaleStorage(prefs)),
          AppSupportedLocales.english,
        );
      },
    );

    test(
      '5. BankingFailureMessageMapper returns localized Arabic messages when passed Arabic l10n',
      () {
        final arL10n = lookupAppLocalizations(AppSupportedLocales.arabic);
        final insufficientFunds = InsufficientFundsFailure(
          requiredAmount: usd(20000),
          availableAmount: usd(5000),
        );

        expect(
          BankingFailureMessageMapper.forDashboard(
            insufficientFunds,
            l10n: arL10n,
          ),
          arL10n.errorInsufficientBalance,
        );
        expect(
          BankingFailureMessageMapper.forDashboard(
            const UnauthenticatedFailure(code: 'session_expired'),
            l10n: arL10n,
          ),
          arL10n.errorSessionExpired,
        );
        expect(
          BankingFailureMessageMapper.forLogin(
            const UnauthenticatedFailure(code: 'invalid_credentials'),
            l10n: arL10n,
          ),
          arL10n.errorInvalidCredentials,
        );
        expect(
          BankingFailureMessageMapper.forRegister(
            const ConflictFailure(resource: 'user', code: 'duplicate_email'),
            l10n: arL10n,
          ),
          arL10n.errorDuplicateEmail,
        );
        expect(
          BankingFailureMessageMapper.forSplash(
            const NetworkFailure(),
            l10n: arL10n,
          ),
          arL10n.errorNetwork,
        );
      },
    );

    testWidgets(
      '6. Representative forms, dialogs, clipboard SnackBars, and validation errors render in Arabic',
      (tester) async {
        await initMockBackend();
        await api.register(email: 'alice@example.com', password: 'secret123');

        String? copiedText;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<dynamic, dynamic>;
                copiedText = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('ar-dialogs'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.arabic,
              ),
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

        // Copy account number shows Arabic confirmation SnackBar.
        await tester.tap(find.byIcon(Icons.copy_rounded).first);
        await tester.pumpAndSettle();
        expect(copiedText, 'NB-200001');
        expect(find.text('تم نسخ رقم الحساب'), findsOneWidget);
        ScaffoldMessenger.of(
          tester.element(find.byType(DashboardScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        // Open Withdraw dialog in Arabic and trigger insufficient funds error.
        await tester.tap(find.text('سحب').first);
        await tester.pumpAndSettle();
        expect(find.text('أدخل المبلغ'), findsOneWidget);
        expect(find.text('إلغاء'), findsOneWidget);
        expect(find.text('تأكيد'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '99999.00');
        await tester.tap(find.text('تأكيد'));
        await tester.pumpAndSettle();
        expect(find.text('الرصيد غير كافٍ'), findsOneWidget);
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        // Open Transfer dialog in Arabic.
        await tester.tap(find.text('تحويل').first);
        await tester.pumpAndSettle();
        expect(find.text('رقم حساب المستلم (NB-...)'), findsOneWidget);
        expect(find.text('المبلغ'), findsOneWidget);
        expect(find.text('إرسال'), findsOneWidget);
        await tester.tap(find.text('إلغاء'));
        await tester.pumpAndSettle();

        // Register validation & confirmation-required message in Arabic.
        final remoteAuth = _RemoteStubAuthRepository(
          registerResult: const Success<RegistrationResult>(
            RegistrationConfirmationRequired(email: 'alice@example.com'),
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('ar-register-remote'),
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              remoteAuthSessionEventsProvider.overrideWithValue(null),
              authRepositoryProvider.overrideWithValue(remoteAuth),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.arabic,
              ),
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
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(ElevatedButton, 'إنشاء حساب'));
        await tester.pump();
        expect(
          find.text('لا يمكن ترك البريد الإلكتروني فارغاً'),
          findsOneWidget,
        );
        ScaffoldMessenger.of(
          tester.element(find.byType(RegisterScreen)),
        ).clearSnackBars();
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextField).at(0),
          'alice@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'secret123');
        await tester.tap(find.widgetWithText(ElevatedButton, 'إنشاء حساب'));
        await tester.pumpAndSettle();
        expect(
          find.text('تحقق من alice@example.com لتأكيد حسابك قبل تسجيل الدخول.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '7. Auth guards and Remote Mode isolation remain unchanged under Arabic locale',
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
          balance: usd(250000),
          status: BankAccountStatus.active,
        );
        final authRepo = _RemoteStubAuthRepository(
          currentUserResult: Success<User?>(remoteUser),
        );
        final accountRepo = _RemoteStubAccountRepository(
          account: remoteAccount,
        );
        final txRepo = _RemoteStubTransactionRepository();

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
                _RemoteStubCardRepository(),
              ),
              initialLocaleProvider.overrideWithValue(
                AppSupportedLocales.arabic,
              ),
            ],
            child: const NovaBankApp(),
          ),
        );

        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(
          find.text('الإيداعات في الوضع البعيد مقتصرة على المسؤولين.'),
          findsOneWidget,
        );

        await tester.tap(find.byIcon(Icons.logout).first);
        await tester.pumpAndSettle();

        expect(authRepo.logoutCalls, 1);
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('سجّل الدخول إلى حسابك'), findsOneWidget);
      },
    );
  });
}
