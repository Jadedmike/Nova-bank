import 'dart:typed_data';

import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/locale_provider.dart';
import 'package:bank_systm/app/router/app_router.dart';
import 'package:bank_systm/app/router/app_routes.dart';
import 'package:bank_systm/app/router/auth_navigation_notifier.dart';
import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_account_repository.dart';
import 'package:bank_systm/data/repositories/mock_transaction_repository.dart';
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/auth/register_screen.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/widgets/locale_selector_chips.dart';
import 'package:bank_systm/presentation/widgets/transaction_list_tile.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';

/// Delegating account repository that counts calls and records idempotency
/// keys without altering any financial semantics.
class _CountingAccountRepository implements AccountRepository {
  final AccountRepository _delegate;

  int getCurrentAccountCalls = 0;
  int depositCalls = 0;
  int withdrawCalls = 0;
  int transferCalls = 0;
  final List<String> transferIdempotencyKeys = <String>[];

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
    return _delegate.getCurrentAccount();
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) {
    depositCalls += 1;
    return _delegate.deposit(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) {
    withdrawCalls += 1;
    return _delegate.withdraw(amount: amount, idempotencyKey: idempotencyKey);
  }

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) {
    transferCalls += 1;
    transferIdempotencyKeys.add(idempotencyKey);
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

void _setViewport(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Finder _inDialog(Finder finder) =>
    find.descendant(of: find.byType(AlertDialog), matching: finder);

void main() {
  const boxName = 'phase_03_1_ux_test_box';
  late Box<Map> box;
  late DateTime currentUtcTime;
  late MockBankingApi api;
  late _CountingAccountRepository accountRepo;
  late _CountingTransactionRepository transactionRepo;
  late InMemoryLocalePreferencesStorage localeStorage;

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
    final store = MockBankStore(box: box, config: config);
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
    accountRepo = _CountingAccountRepository(MockAccountRepository(api: api));
    transactionRepo = _CountingTransactionRepository(
      MockTransactionRepository(api: api),
    );
    localeStorage = InMemoryLocalePreferencesStorage();
  }

  tearDown(() async {
    if (Hive.isBoxOpen(boxName)) {
      await box.clear();
      await box.close();
    }
    await Hive.close();
  });

  Widget buildApp({
    required AuthNavigationStatus status,
    required String location,
    Locale initialLocale = AppSupportedLocales.english,
  }) {
    return ProviderScope(
      overrides: [
        mockBankingApiProvider.overrideWithValue(api),
        accountRepositoryProvider.overrideWithValue(accountRepo),
        transactionRepositoryProvider.overrideWithValue(transactionRepo),
        localePreferencesStorageProvider.overrideWithValue(localeStorage),
        initialLocaleProvider.overrideWithValue(initialLocale),
        initialAuthNavigationStatusProvider.overrideWithValue(status),
        appRouterInitialLocationProvider.overrideWithValue(location),
      ],
      child: const NovaBankApp(),
    );
  }

  Widget buildDashboard({Locale initialLocale = AppSupportedLocales.english}) {
    return buildApp(
      status: AuthNavigationStatus.authenticated,
      location: AppRoutes.dashboardPath,
      initialLocale: initialLocale,
    );
  }

  Widget buildTile(BankTransaction tx, {Locale locale = const Locale('en')}) {
    return MaterialApp(
      theme: AppTheme.darkTheme,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(2.0)),
        child: child!,
      ),
      home: Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[TransactionListTile(transaction: tx)],
        ),
      ),
    );
  }

  void expectFullyRendered(WidgetTester tester, Finder textFinder) {
    expect(textFinder, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(textFinder);
    expect(paragraph.didExceedMaxLines, isFalse);
  }

  group('Phase 03.1 — TransactionListTile counterparty readability', () {
    final timestamp = DateTime.utc(2026, 11, 22, 10, 30);
    final outgoing = BankTransaction(
      id: 'tx-out',
      accountId: 'NB-200001',
      type: BankTransactionType.transferDebit,
      amount: Money.fromMinorUnits(123456789, currencyCode: 'USD'),
      createdAt: timestamp,
      description: 'Transfer to NB-100001',
    );
    final incoming = BankTransaction(
      id: 'tx-in',
      accountId: 'NB-200001',
      type: BankTransactionType.transferCredit,
      amount: Money.fromMinorUnits(123456789, currencyCode: 'USD'),
      createdAt: timestamp,
      description: 'Transfer from NB-100001',
    );

    for (final locale in AppSupportedLocales.values) {
      testWidgets(
        'outgoing transfer keeps full recipient readable at 320px / 2.0x (${locale.languageCode})',
        (tester) async {
          _setViewport(tester, const Size(320, 900));
          await tester.pumpWidget(buildTile(outgoing, locale: locale));
          await tester.pumpAndSettle();

          final l10n = lookupAppLocalizations(locale);
          final counterparty = find.text(l10n.transferTo('NB-100001'));
          final amount = find.text('-USD 1234567.89');
          expectFullyRendered(tester, counterparty);
          expectFullyRendered(tester, amount);
          expect(
            tester.getTopLeft(counterparty).dy,
            greaterThan(tester.getTopLeft(find.text(l10n.transfer)).dy),
          );
          expect(tester.widget<Text>(amount).textDirection, TextDirection.ltr);
          expect(tester.takeException(), isNull);
        },
      );

      testWidgets(
        'incoming transfer keeps full sender readable at 320px / 2.0x (${locale.languageCode})',
        (tester) async {
          _setViewport(tester, const Size(320, 900));
          await tester.pumpWidget(buildTile(incoming, locale: locale));
          await tester.pumpAndSettle();

          final l10n = lookupAppLocalizations(locale);
          expectFullyRendered(
            tester,
            find.text(l10n.transferFrom('NB-100001')),
          );
          expectFullyRendered(tester, find.text('+USD 1234567.89'));
          expectFullyRendered(
            tester,
            find.text(TransactionListTile.formatTimestamp(timestamp)),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('Phase 03.1 — financial dialogs', () {
    testWidgets(
      'Withdraw shows available balance, inline validation and mutation errors, clears on edit, and success only after success',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await tester.pumpWidget(buildDashboard());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Withdraw').first);
        await tester.pumpAndSettle();

        expect(_inDialog(find.text('Available: USD 5000.00')), findsOneWidget);
        final field = tester.widget<TextField>(
          _inDialog(find.byType(TextField)),
        );
        expect(field.decoration?.labelText, 'Amount');
        expect(field.textInputAction, TextInputAction.done);

        // Validation error stays inside the dialog without calling the repo.
        await tester.enterText(_inDialog(find.byType(TextField)), 'abc');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Enter valid amount')), findsOneWidget);
        expect(accountRepo.withdrawCalls, 0);

        // Editing clears the inline error.
        await tester.enterText(_inDialog(find.byType(TextField)), '99999');
        await tester.pump();
        expect(find.text('Enter valid amount'), findsNothing);

        // Mutation failure is displayed inline and the dialog stays open.
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(accountRepo.withdrawCalls, 1);
        expect(_inDialog(find.text('Insufficient balance')), findsOneWidget);
        expect(find.textContaining('Withdrew'), findsNothing);

        await tester.enterText(_inDialog(find.byType(TextField)), '50');
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();

        expect(accountRepo.withdrawCalls, 2);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Withdrew USD 50.00'), findsOneWidget);
        expect(find.text('USD 4950.00'), findsOneWidget);
      },
    );

    testWidgets('Mock Deposit shows success only after the deposit succeeds', (
      tester,
    ) async {
      await initTestBackend();
      await api.register(username: 'Alice', password: 'secret123');
      await tester.pumpWidget(buildDashboard());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Deposit').first);
      await tester.pumpAndSettle();
      expect(_inDialog(find.textContaining('Available:')), findsNothing);

      await tester.enterText(_inDialog(find.byType(TextField)), '0');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(_inDialog(find.text('Enter valid amount')), findsOneWidget);
      expect(find.textContaining('Deposited'), findsNothing);

      await tester.enterText(_inDialog(find.byType(TextField)), '10');
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(accountRepo.depositCalls, 1);
      expect(find.text('Deposited USD 10.00'), findsOneWidget);
    });

    testWidgets(
      'Transfer review step: validation, no execution before confirm, Back restores editing, single execution on confirm',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await tester.pumpWidget(buildDashboard());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Transfer').first);
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Available: USD 5000.00')), findsOneWidget);

        final fields = _inDialog(find.byType(TextField));
        expect(
          tester.widget<TextField>(fields.at(0)).decoration?.labelText,
          'Recipient account',
        );
        expect(
          tester.widget<TextField>(fields.at(0)).textInputAction,
          TextInputAction.next,
        );
        expect(
          tester.widget<TextField>(fields.at(1)).decoration?.labelText,
          'Amount',
        );

        // Invalid input shows inline error and never enters review.
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('Enter valid data')), findsOneWidget);
        expect(find.text('Review Transfer'), findsNothing);

        await tester.enterText(fields.at(0), 'NB-100001');
        await tester.enterText(fields.at(1), '100');
        expect(find.text('Enter valid data'), findsNothing);
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();

        // Review shows summary without executing.
        expect(find.text('Review Transfer'), findsOneWidget);
        expect(_inDialog(find.text('NB-100001')), findsOneWidget);
        expect(_inDialog(find.text('USD 100.00')), findsOneWidget);
        expect(_inDialog(find.byType(TextField)), findsNothing);
        expect(accountRepo.transferCalls, 0);

        // Back returns to editable form with inputs preserved.
        await tester.tap(find.text('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Review Transfer'), findsNothing);
        expect(_inDialog(find.byType(TextField)), findsNWidgets(2));
        expect(find.text('NB-100001'), findsOneWidget);
        expect(accountRepo.transferCalls, 0);

        // Edited amount is reflected (no stale confirmation data).
        await tester.enterText(_inDialog(find.byType(TextField)).at(1), '25');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('USD 25.00')), findsOneWidget);
        expect(find.text('USD 100.00'), findsNothing);

        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(accountRepo.transferCalls, 1);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.text('Transferred USD 25.00 to NB-100001'), findsOneWidget);
        expect(find.text('USD 4975.00'), findsOneWidget);
      },
    );

    testWidgets(
      'Transfer failure stays inline, shows no success, and retry after edit uses a new idempotency key',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await tester.pumpWidget(buildDashboard());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Transfer').first);
        await tester.pumpAndSettle();
        final fields = _inDialog(find.byType(TextField));
        await tester.enterText(fields.at(0), 'NB-999999');
        await tester.enterText(fields.at(1), '10');
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(accountRepo.transferCalls, 1);
        expect(
          _inDialog(find.text('Recipient account not found')),
          findsOneWidget,
        );
        expect(find.textContaining('Transferred'), findsNothing);

        await tester.enterText(
          _inDialog(find.byType(TextField)).at(0),
          'NB-100001',
        );
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Transfer'));
        await tester.pumpAndSettle();

        expect(accountRepo.transferCalls, 2);
        expect(
          accountRepo.transferIdempotencyKeys[0],
          isNot(accountRepo.transferIdempotencyKeys[1]),
        );
        expect(find.text('Transferred USD 10.00 to NB-100001'), findsOneWidget);
      },
    );
  });

  group('Phase 03.1 — refresh, preview, and See all', () {
    testWidgets(
      'RefreshIndicator reuses existing notifier refresh per tab and tab switches trigger no requests',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await tester.pumpWidget(buildDashboard());
        await tester.pumpAndSettle();

        final baseAccount = accountRepo.getCurrentAccountCalls;
        final baseTx = transactionRepo.getTransactionsCalls;

        Future<void> pullToRefresh() async {
          await tester.fling(
            find.byType(CustomScrollView).hitTestable().first,
            const Offset(0, 400),
            1000,
          );
          await tester.pumpAndSettle();
        }

        // Home refreshes account then transactions.
        await pullToRefresh();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(transactionRepo.getTransactionsCalls, baseTx + 1);

        // Switching tab does not issue requests (IndexedStack preserved).
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(transactionRepo.getTransactionsCalls, baseTx + 1);

        // Activity refreshes only transactions.
        await pullToRefresh();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(transactionRepo.getTransactionsCalls, baseTx + 2);

        // Account refreshes only account data.
        await tester.tap(find.text('Account').last);
        await tester.pumpAndSettle();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        await pullToRefresh();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 2);
        expect(transactionRepo.getTransactionsCalls, baseTx + 2);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Home previews at most five transactions and See all opens Activity with full history',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        for (var i = 1; i <= 7; i++) {
          currentUtcTime = DateTime.utc(2026, 11, 19, 12, i);
          await api.deposit(amount: usd(i * 100), idempotencyKey: 'seed-$i');
        }

        _setViewport(tester, const Size(430, 3000));
        await tester.pumpWidget(buildDashboard());
        await tester.pumpAndSettle();

        expect(find.byType(TransactionListTile), findsNWidgets(5));
        expect(find.text('See all'), findsOneWidget);
        final txCallsBefore = transactionRepo.getTransactionsCalls;

        await tester.tap(find.text('See all'));
        await tester.pumpAndSettle();

        expect(find.text('Transaction history'), findsOneWidget);
        expect(find.byType(TransactionListTile), findsNWidgets(7));
        expect(transactionRepo.getTransactionsCalls, txCallsBefore);
        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.selectedIndex, 1);
      },
    );
  });

  group('Phase 03.1 — pre-auth language selector and auth forms', () {
    Future<void> verifyLocaleSwitch(
      WidgetTester tester, {
      required Type screenType,
    }) async {
      expect(find.byType(LocaleSelectorChips), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(screenType)),
      );
      final routerBefore = container.read(appRouterProvider);
      final authBefore = container.read(authNavigationProvider);

      await tester.tap(find.text('العربية'));
      await tester.pumpAndSettle();

      expect(container.read(appLocaleProvider), AppSupportedLocales.arabic);
      expect(await localeStorage.readLanguageCode(), 'ar');
      expect(
        Directionality.of(tester.element(find.byType(screenType))),
        TextDirection.rtl,
      );
      expect(
        identical(container.read(appRouterProvider), routerBefore),
        isTrue,
      );
      expect(container.read(authNavigationProvider), authBefore);
      expect(find.byType(screenType), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      expect(
        Directionality.of(tester.element(find.byType(screenType))),
        TextDirection.ltr,
      );
      expect(await localeStorage.readLanguageCode(), 'en');
      expect(
        identical(container.read(appRouterProvider), routerBefore),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    }

    TextField emailField(WidgetTester tester, Type screenType) {
      return tester.widget<TextField>(
        find
            .descendant(
              of: find.byType(screenType),
              matching: find.byType(TextField),
            )
            .first,
      );
    }

    testWidgets(
      'Login: locale switching updates direction, persists, preserves router and auth; email keyboard',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        await api.logout();
        _setViewport(tester, const Size(360, 800));
        await tester.pumpWidget(
          buildApp(
            status: AuthNavigationStatus.unauthenticatedHasUsers,
            location: AppRoutes.loginPath,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          emailField(tester, LoginScreen).keyboardType,
          TextInputType.emailAddress,
        );
        await verifyLocaleSwitch(tester, screenType: LoginScreen);
      },
    );

    testWidgets(
      'Register: locale switching updates direction, persists, preserves router and auth; email keyboard',
      (tester) async {
        await initTestBackend();
        _setViewport(tester, const Size(360, 800));
        await tester.pumpWidget(
          buildApp(
            status: AuthNavigationStatus.unauthenticatedNoUsers,
            location: AppRoutes.registerPath,
          ),
        );
        await tester.pumpAndSettle();

        expect(
          emailField(tester, RegisterScreen).keyboardType,
          TextInputType.emailAddress,
        );
        final passwordFields = find.descendant(
          of: find.byType(RegisterScreen),
          matching: find.byType(TextField),
        );
        expect(
          tester.widget<TextField>(passwordFields.at(1)).obscureText,
          isTrue,
        );
        await verifyLocaleSwitch(tester, screenType: RegisterScreen);
      },
    );
  });

  group('Phase 03.1 — Arabic layout', () {
    testWidgets(
      'Arabic dashboard renders RTL, localized See all, and transfer review flow without overflow',
      (tester) async {
        await initTestBackend();
        await api.register(username: 'Alice', password: 'secret123');
        currentUtcTime = DateTime.utc(2026, 11, 19, 12, 1);
        await api.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(1000),
          idempotencyKey: 'seed-transfer',
        );

        _setViewport(tester, const Size(360, 1200));
        await tester.pumpWidget(
          buildDashboard(initialLocale: AppSupportedLocales.arabic),
        );
        await tester.pumpAndSettle();

        expect(
          Directionality.of(tester.element(find.byType(DashboardScreen))),
          TextDirection.rtl,
        );
        expect(find.text('عرض الكل'), findsOneWidget);
        expectFullyRendered(tester, find.text('إلى NB-100001'));

        await tester.tap(find.text('تحويل').first);
        await tester.pumpAndSettle();
        expect(_inDialog(find.text('المتاح: USD 4990.00')), findsOneWidget);

        final fields = _inDialog(find.byType(TextField));
        await tester.enterText(fields.at(0), 'NB-100001');
        await tester.enterText(fields.at(1), '5');
        await tester.tap(find.text('إرسال'));
        await tester.pumpAndSettle();

        expect(find.text('مراجعة التحويل'), findsOneWidget);
        expect(find.text('تأكيد التحويل'), findsOneWidget);
        expect(find.text('رجوع'), findsOneWidget);
        expect(accountRepo.transferCalls, 0);

        await tester.tap(find.text('تأكيد التحويل'));
        await tester.pumpAndSettle();
        expect(accountRepo.transferCalls, 1);
        expect(find.byType(AlertDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
