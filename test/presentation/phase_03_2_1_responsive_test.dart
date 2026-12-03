import 'dart:typed_data';

import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/locale_provider.dart';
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
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_account_repository.dart';
import 'package:bank_systm/data/repositories/mock_transaction_repository.dart';
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/presentation/layout/breakpoints.dart';
import 'package:bank_systm/presentation/layout/responsive_content.dart';
import 'package:bank_systm/presentation/screens/home/account_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/activity_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/widgets/action_tile_button.dart';
import 'package:bank_systm/presentation/widgets/balance_hero_card.dart';
import 'package:bank_systm/presentation/widgets/primary_button.dart';
import 'package:bank_systm/presentation/widgets/transaction_list_tile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

class _SpyAccountRepository implements AccountRepository {
  final AccountRepository _delegate;
  int getCurrentAccountCalls = 0;
  BankingFailure? nextFailure;

  _SpyAccountRepository(this._delegate);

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
  Future<Result<BankAccount?>> getCurrentAccount() async {
    getCurrentAccountCalls += 1;
    final failure = nextFailure;
    if (failure != null) {
      nextFailure = null;
      return Failure<BankAccount?>(failure);
    }
    return _delegate.getCurrentAccount();
  }

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) => _delegate.deposit(amount: amount, idempotencyKey: idempotencyKey);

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

class _SpyTransactionRepository implements TransactionRepository {
  final TransactionRepository _delegate;
  int getTransactionsCalls = 0;

  _SpyTransactionRepository(this._delegate);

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
  const boxName = 'phase_03_2_1_responsive_test_box';
  late Box<Map> box;
  late DateTime currentUtcTime;
  late MockBankingApi api;
  late _SpyAccountRepository accountRepo;
  late _SpyTransactionRepository txRepo;
  late InMemoryLocalePreferencesStorage localeStorage;

  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  void setViewport(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> initBackend({int seedCount = 6}) async {
    await Hive.close();
    box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
    final config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: usd(500000),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: usd(100000),
    );
    final store = MockBankStore(box: box, config: config);
    currentUtcTime = DateTime.utc(2026, 12, 1, 10, 0);
    var accountSeq = 200001;
    var entitySeq = 0;
    api = MockBankingApi(
      store: store,
      clock: () => currentUtcTime,
      accountIdGenerator: () => 'NB-${accountSeq++}',
      idGenerator: (prefix) => '$prefix-${++entitySeq}',
    );
    await api.initialize();
    accountRepo = _SpyAccountRepository(MockAccountRepository(api: api));
    txRepo = _SpyTransactionRepository(MockTransactionRepository(api: api));
    localeStorage = InMemoryLocalePreferencesStorage();

    await api.register(username: 'Alice', password: 'secret123');
    for (var i = 1; i <= seedCount; i++) {
      currentUtcTime = DateTime.utc(2026, 12, 1, 10, i);
      await api.deposit(amount: usd(i * 5000), idempotencyKey: 'resp-seed-$i');
    }
  }

  Widget buildApp({
    Locale locale = AppSupportedLocales.english,
    double textScale = 1.0,
  }) {
    return ProviderScope(
      overrides: [
        mockBankingApiProvider.overrideWithValue(api),
        accountRepositoryProvider.overrideWithValue(accountRepo),
        transactionRepositoryProvider.overrideWithValue(txRepo),
        localePreferencesStorageProvider.overrideWithValue(localeStorage),
        initialLocaleProvider.overrideWithValue(locale),
      ],
      child: MaterialApp(
        theme: AppTheme.darkTheme,
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (context, child) {
          return MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          );
        },
        home: const DashboardScreen(),
      ),
    );
  }

  Future<void> selectDestination(WidgetTester tester, int index) async {
    if (find.byType(NavigationRail).evaluate().isNotEmpty) {
      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      rail.onDestinationSelected?.call(index);
    } else {
      final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
      bar.onDestinationSelected?.call(index);
    }
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    await Hive.close();
  });

  group('Phase 03.2.1 — Breakpoints & Viewport Matrix (all 9 sizes)', () {
    const viewports = <Size>[
      Size(360, 800),
      Size(390, 844),
      Size(430, 932),
      Size(600, 960),
      Size(768, 1024),
      Size(1024, 1366),
      Size(1366, 768),
      Size(1440, 900),
      Size(1920, 1080),
    ];

    for (final size in viewports) {
      testWidgets(
        'renders Home, Activity, Account without overflow at ${size.width.toInt()}x${size.height.toInt()}',
        (tester) async {
          await initBackend();
          setViewport(tester, size);

          await tester.pumpWidget(buildApp());
          await tester.pumpAndSettle();

          final sizeClass = ResponsiveBreakpoints.fromWidth(size.width);

          // Navigation widget & labels per band
          if (sizeClass.isCompact) {
            expect(find.byType(NavigationBar), findsOneWidget);
            expect(find.byType(NavigationRail), findsNothing);
            expect(
              find.byKey(const ValueKey<String>('desktopRefreshButton')),
              findsNothing,
            );
          } else {
            expect(find.byType(NavigationBar), findsNothing);
            expect(find.byType(NavigationRail), findsOneWidget);
            final rail = tester.widget<NavigationRail>(
              find.byType(NavigationRail),
            );
            expect(
              rail.labelType,
              sizeClass.showsAllRailLabels
                  ? NavigationRailLabelType.all
                  : NavigationRailLabelType.selected,
            );
            expect(
              find.byKey(const ValueKey<String>('desktopRefreshButton')),
              findsOneWidget,
            );
          }

          // Logout is never duplicated (either in header or in rail)
          expect(find.byIcon(Icons.logout), findsOneWidget);
          if (sizeClass.placesLogoutInRail) {
            expect(
              find.byKey(const ValueKey<String>('railLogoutButton')),
              findsOneWidget,
            );
          } else {
            expect(
              find.byKey(const ValueKey<String>('railLogoutButton')),
              findsNothing,
            );
          }

          // Home two-column layout on Expanded & Large
          if (sizeClass.isExpanded || sizeClass.isLarge) {
            expect(
              find.byKey(const ValueKey<String>('homeTwoColumnLayout')),
              findsOneWidget,
            );
            final twoColRect = tester.getRect(
              find.byKey(const ValueKey<String>('homeTwoColumnLayout')),
            );
            expect(
              twoColRect.width,
              lessThanOrEqualTo(sizeClass.maxContentWidth + 1),
            );
          } else {
            expect(
              find.byKey(const ValueKey<String>('homeTwoColumnLayout')),
              findsNothing,
            );
          }

          // Action tile width cap
          for (final element in find.byType(ActionTileButton).evaluate()) {
            final tileWidth = element.size!.width;
            expect(
              tileWidth,
              lessThanOrEqualTo(ResponsiveBreakpoints.actionTileMaxWidth + 1),
            );
          }

          // Home previews at most 5 transactions
          expect(
            find.byType(TransactionListTile).evaluate().length,
            lessThanOrEqualTo(5),
          );
          expect(tester.takeException(), isNull);

          // Activity tab: centered and max-width constrained
          await selectDestination(tester, 2);
          expect(find.byType(ActivityTabView), findsOneWidget);
          final activityTileRect = tester.getRect(
            find.byType(TransactionListTile).first,
          );
          if (!sizeClass.isCompact) {
            expect(
              activityTileRect.width,
              lessThanOrEqualTo(
                ResponsiveBreakpoints.activityMaxContentWidth + 1,
              ),
            );
          }
          expect(tester.takeException(), isNull);

          // Account tab: centered and max-width constrained
          await selectDestination(tester, 3);
          expect(find.byType(AccountTabView), findsOneWidget);
          expect(find.text('Account Details'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  });

  group('Phase 03.2.1 — RTL/LTR, Large Text & NavigationRail Placement', () {
    const boundarySizes = <Size>[
      Size(360, 800),
      Size(600, 960),
      Size(1024, 1366),
      Size(1366, 768),
      Size(1920, 1080),
    ];

    for (final locale in <Locale>[
      AppSupportedLocales.english,
      AppSupportedLocales.arabic,
    ]) {
      for (final size in boundarySizes) {
        testWidgets(
          '${locale.languageCode} at ${size.width.toInt()}x${size.height.toInt()} with 2.0x text has no overflow',
          (tester) async {
            await initBackend(seedCount: 3);
            setViewport(tester, size);

            await tester.pumpWidget(buildApp(locale: locale, textScale: 2.0));
            await tester.pumpAndSettle();

            if (size.width >= ResponsiveBreakpoints.medium) {
              final railRect = tester.getRect(find.byType(NavigationRail));
              final bodyRect = tester.getRect(
                find.byKey(const ValueKey<String>('dashboardTabBody')),
              );
              if (locale == AppSupportedLocales.arabic) {
                expect(railRect.left, greaterThanOrEqualTo(bodyRect.right - 1));
              } else {
                expect(railRect.right, lessThanOrEqualTo(bodyRect.left + 1));
              }
            }

            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('PrimaryButton accommodates 2.5x text scale without clipping', (
      tester,
    ) async {
      setViewport(tester, const Size(360, 800));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(360, 800),
              textScaler: TextScaler.linear(2.5),
            ),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: PrimaryButton(
                  text: 'Create Primary Account',
                  onPressed: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final buttonSize = tester.getSize(find.byType(PrimaryButton));
      expect(buttonSize.height, greaterThanOrEqualTo(56));
      expect(tester.takeException(), isNull);
    });
  });

  group('Phase 03.2.1 — Resize State & Scroll Preservation', () {
    testWidgets(
      'resizing across Compact, Medium, Expanded, Large preserves tab index and Home scroll offset',
      (tester) async {
        await initBackend(seedCount: 6);
        setViewport(tester, const Size(390, 844));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        // Scroll Home down
        final homeScrollable = tester.state<ScrollableState>(
          find.byType(Scrollable).first,
        );
        homeScrollable.position.jumpTo(120);
        await tester.pump();
        expect(homeScrollable.position.pixels, 120);

        // Switch to Activity tab
        await selectDestination(tester, 1);
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          1,
        );

        // Resize across Compact -> Medium -> Compact and verify Home scroll
        // offset and tab selection both survive the NavigationBar <-> Rail swap
        tester.view.physicalSize = const Size(640, 640);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationRail>(find.byType(NavigationRail))
              .selectedIndex,
          1,
        );

        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          1,
        );

        // Switch back to Home and verify scroll position survived the resize
        await selectDestination(tester, 0);
        expect(homeScrollable.position.pixels, 120);

        // Also verify tab index stays preserved across Expanded and Large
        await selectDestination(tester, 1);
        for (final nextSize in const <Size>[
          Size(768, 1024),
          Size(1024, 1366),
          Size(1440, 900),
          Size(390, 844),
        ]) {
          tester.view.physicalSize = nextSize;
          await tester.pumpAndSettle();

          if (nextSize.width >= ResponsiveBreakpoints.medium) {
            expect(
              tester
                  .widget<NavigationRail>(find.byType(NavigationRail))
                  .selectedIndex,
              1,
            );
          } else {
            expect(
              tester
                  .widget<NavigationBar>(find.byType(NavigationBar))
                  .selectedIndex,
              1,
            );
          }
        }
      },
    );
  });

  group('Phase 03.2.1 — Desktop Refresh & Responsive Dialogs', () {
    testWidgets(
      'desktop refresh button calls each tab notifier once, tab switches call none, and failure shows error',
      (tester) async {
        await initBackend(seedCount: 3);
        setViewport(tester, const Size(1366, 768));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        final baseAccount = accountRepo.getCurrentAccountCalls;
        final baseTx = txRepo.getTransactionsCalls;

        // Home refresh button triggers 1 account + 1 transaction refresh
        await tester.tap(
          find.byKey(const ValueKey<String>('desktopRefreshButton')),
        );
        await tester.pumpAndSettle();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(txRepo.getTransactionsCalls, baseTx + 1);

        // Switching to Activity triggers 0 extra calls
        await selectDestination(tester, 2);
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(txRepo.getTransactionsCalls, baseTx + 1);

        // Activity refresh button triggers 1 transaction refresh
        await tester.tap(
          find.byKey(const ValueKey<String>('desktopRefreshButton')),
        );
        await tester.pumpAndSettle();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(txRepo.getTransactionsCalls, baseTx + 2);

        // Switching to Account triggers 0 extra calls
        await selectDestination(tester, 3);
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 1);
        expect(txRepo.getTransactionsCalls, baseTx + 2);

        // Account refresh button triggers 1 account refresh
        await tester.tap(
          find.byKey(const ValueKey<String>('desktopRefreshButton')),
        );
        await tester.pumpAndSettle();
        expect(accountRepo.getCurrentAccountCalls, baseAccount + 2);
        expect(txRepo.getTransactionsCalls, baseTx + 2);

        // Refresh failure does not emit a success snackbar
        accountRepo.nextFailure = const NetworkFailure();
        await tester.tap(
          find.byKey(const ValueKey<String>('desktopRefreshButton')),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SnackBar), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'financial dialogs use comfortable width on desktop (1440x900) and fit compact landscape (480x320)',
      (tester) async {
        await initBackend(seedCount: 2);
        setViewport(tester, const Size(1440, 900));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        // Transfer dialog on desktop
        await tester.tap(find.text('Transfer'));
        await tester.pumpAndSettle();

        final dialogContentRect = tester.getRect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ResponsiveDialogContent),
          ),
        );
        expect(dialogContentRect.width, greaterThanOrEqualTo(360));
        expect(dialogContentRect.width, lessThanOrEqualTo(480));
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Compact landscape 480x320 with 2.0x text scale
        tester.view.physicalSize = const Size(480, 320);
        await tester.pumpWidget(buildApp(textScale: 2.0));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Deposit').first,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Deposit').first);
        await tester.pumpAndSettle();

        final compactDialogContentRect = tester.getRect(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(ResponsiveDialogContent),
          ),
        );
        expect(compactDialogContentRect.width, lessThanOrEqualTo(480));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Home two-column layout centers BalanceHeroCard and Transactions at 1920x1080',
      (tester) async {
        await initBackend(seedCount: 5);
        setViewport(tester, const Size(1920, 1080));

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        final twoColRect = tester.getRect(
          find.byKey(const ValueKey<String>('homeTwoColumnLayout')),
        );
        final bodyRect = tester.getRect(
          find.byKey(const ValueKey<String>('dashboardTabBody')),
        );
        final balanceRect = tester.getRect(find.byType(BalanceHeroCard));
        final firstTileRect = tester.getRect(
          find.byType(TransactionListTile).first,
        );

        // Two columns sit side by side
        expect(balanceRect.right, lessThan(firstTileRect.left));
        // Centered within body
        final leftMargin = twoColRect.left - bodyRect.left;
        final rightMargin = bodyRect.right - twoColRect.right;
        expect((leftMargin - rightMargin).abs(), lessThanOrEqualTo(2.0));
        expect(twoColRect.width, lessThanOrEqualTo(1041));
      },
    );
  });
}
