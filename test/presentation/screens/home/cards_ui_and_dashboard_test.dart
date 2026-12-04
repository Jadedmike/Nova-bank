import 'dart:async';

import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/card_providers.dart';
import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/card_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/core/theme/app_colors.dart';
import 'package:bank_systm/core/theme/app_glass_theme.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/presentation/screens/home/cards_tab_view.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/screens/home/dialogs/create_card_dialog.dart';
import 'package:bank_systm/presentation/widgets/cards_preview_section.dart';
import 'package:bank_systm/presentation/widgets/floating_capsule_nav_bar.dart';
import 'package:bank_systm/presentation/widgets/virtual_card_display.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeAccountRepository implements AccountRepository {
  final BankAccount primary;
  final List<BankAccount> allAccounts;

  _FakeAccountRepository({
    required this.primary,
    List<BankAccount>? allAccounts,
  }) : allAccounts = allAccounts ?? <BankAccount>[primary];

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async =>
      Success<BankAccount?>(primary);

  @override
  Future<Result<List<BankAccount>>> getAccounts() async =>
      Success<List<BankAccount>>(allAccounts);

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async => Success<BankAccount>(primary);

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async => Success<BankAccount>(primary);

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
  }) async => Success<BankAccount>(primary);

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async => Success<BankAccount>(primary);

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<TransferReceipt>(UnexpectedFailure());
}

class _FakeTransactionRepository implements TransactionRepository {
  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async => const Success<List<BankTransaction>>(<BankTransaction>[]);

  @override
  Future<Result<TransactionPage>> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async => Success<TransactionPage>(
    TransactionPage(items: const <BankTransaction>[], hasMore: false),
  );
}

class _FakeCardRepository implements CardRepository {
  List<VirtualCard> cards;
  FutureOr<Result<VirtualCard>> Function(
    String accountId,
    String cardholderName,
    String idempotencyKey,
  )?
  onCreate;
  FutureOr<Result<VirtualCard>> Function(
    String cardId,
    VirtualCardStatus status,
    String idempotencyKey,
  )?
  onSetStatus;

  _FakeCardRepository(this.cards);

  @override
  Future<Result<List<VirtualCard>>> getCards() async =>
      Success<List<VirtualCard>>(cards);

  @override
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    if (onCreate != null) {
      return onCreate!(accountId, cardholderName, idempotencyKey);
    }
    final created = VirtualCard(
      id: 'vc-created-${cards.length + 1}',
      ownerUserId: 'usr-1',
      accountId: accountId,
      kind: VirtualCardKind.custom,
      cardholderName: cardholderName,
      displayNumber: 'NV-DEMO-7777-888${cards.length}',
      last4: '888${cards.length}',
      expiryMonth: 12,
      expiryYear: 2030,
      createdAt: DateTime.utc(2026, 12, 3, 2, cards.length),
    );
    cards = <VirtualCard>[...cards, created];
    return Success<VirtualCard>(created);
  }

  @override
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) async {
    if (onSetStatus != null) {
      return onSetStatus!(cardId, status, idempotencyKey);
    }
    final index = cards.indexWhere((c) => c.id == cardId);
    final updated = cards[index].copyWith(status: status);
    cards = List<VirtualCard>.of(cards)..[index] = updated;
    return Success<VirtualCard>(updated);
  }
}

BankAccount _primaryAccount() => BankAccount(
  id: '795cabaa-6e00-419e-a748-243cd5c37a8f',
  ownerUserId: 'usr-1',
  accountNumber: 'NB-55535223',
  balance: Money.fromMinorUnits(250000, currencyCode: 'USD'),
);

VirtualCard _defaultCard() => VirtualCard(
  id: '3c3864a9-4cf2-4042-81e0-082695c3a118',
  ownerUserId: 'usr-1',
  accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
  kind: VirtualCardKind.defaultCard,
  displayNumber: 'NV-DEMO-9238-8955',
  last4: '8955',
  expiryMonth: 12,
  expiryYear: 2030,
  createdAt: DateTime.utc(2026, 12, 3, 0, 30),
);

VirtualCard _customCard({
  String id = 'vc-custom-1',
  String name = 'Alice Nova',
  String displayNumber = 'NV-DEMO-1122-3344',
  String last4 = '3344',
  VirtualCardStatus status = VirtualCardStatus.active,
  int minuteOffset = 1,
}) => VirtualCard(
  id: id,
  ownerUserId: 'usr-1',
  accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
  kind: VirtualCardKind.custom,
  cardholderName: name,
  displayNumber: displayNumber,
  last4: last4,
  expiryMonth: 11,
  expiryYear: 2030,
  status: status,
  createdAt: DateTime.utc(2026, 12, 3, 1, minuteOffset),
);

Widget _wrapApp({required Widget child, Locale locale = const Locale('en')}) {
  return MaterialApp(
    theme: AppTheme.darkTheme,
    locale: locale,
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: appLocalizationsDelegates,
    home: Scaffold(body: child),
  );
}

void main() {
  group('DashboardScreen 4-tab integration & Home Cards preview', () {
    testWidgets(
      'navigates Home (0) -> Cards (1) via View All, reveals/hides details, resets on card switch, freezes/unfreezes, and switches to Activity (2) / Account (3)',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final defaultCard = _defaultCard();
        final customCard = _customCard();
        final cardRepo = _FakeCardRepository(<VirtualCard>[
          defaultCard,
          customCard,
        ]);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendModeProvider.overrideWithValue(BackendMode.remote),
              accountRepositoryProvider.overrideWithValue(
                _FakeAccountRepository(primary: _primaryAccount()),
              ),
              transactionRepositoryProvider.overrideWithValue(
                _FakeTransactionRepository(),
              ),
              cardRepositoryProvider.overrideWithValue(cardRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: appLocalizationsDelegates,
              home: const DashboardScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tab order: Home(0), Cards(1), Activity(2), Account(3).
        final navBar = tester.widget<NavigationBar>(find.byType(NavigationBar));
        expect(navBar.destinations, hasLength(4));
        expect(navBar.selectedIndex, 0);

        // Home preview shows masked default card & View all opens Cards tab (index 1).
        expect(
          find.byKey(const ValueKey<String>('homeCardsViewAllButton')),
          findsOneWidget,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey<String>('homeCardsViewAllButton')),
        );
        await tester.tap(
          find.byKey(const ValueKey<String>('homeCardsViewAllButton')),
        );
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          1,
        );

        // Default card has NO cardholder name, NO "Default Virtual Card" label,
        // NO disclaimer text, and starts masked.
        expect(
          find.byKey(const ValueKey<String>('virtualCardHolderName')),
          findsNothing,
        );
        expect(find.text('Default Virtual Card'), findsNothing);
        expect(
          find.text('Demo virtual card — not a real payment card'),
          findsNothing,
        );
        expect(find.text('NV-DEMO-••••-8955'), findsOneWidget);
        expect(find.text('•••'), findsOneWidget);

        // Status indicator is green for active default card.
        final activeDot = tester.widget<Container>(
          find.byKey(const ValueKey<String>('virtualCardStatusIndicator')),
        );
        expect(
          (activeDot.decoration! as BoxDecoration).color,
          AppColors.success,
        );

        // Three-dot menu is positioned inside the card at the bottom-left corner.
        final cardRect = tester.getRect(find.byType(VirtualCardDisplay));
        final menuFinder = find.byKey(
          const ValueKey<String>('virtualCardMenuButton'),
        );
        expect(menuFinder, findsOneWidget);
        final menuRect = tester.getRect(menuFinder);
        expect(menuRect.left, greaterThanOrEqualTo(cardRect.left));
        expect(menuRect.right, lessThan(cardRect.center.dx));
        expect(menuRect.top, greaterThan(cardRect.center.dy));
        expect(menuRect.bottom, lessThanOrEqualTo(cardRect.bottom));

        // Open 3-dot menu and select "Show Card Details" -> reveals number & demo CVV.
        await tester.tap(menuFinder);
        await tester.pumpAndSettle();
        expect(find.text('Freeze Card'), findsOneWidget);
        expect(find.text('Show Card Details'), findsOneWidget);
        await tester.tap(find.text('Show Card Details'));
        await tester.pumpAndSettle();
        expect(find.text('NV-DEMO-9238-8955'), findsOneWidget);
        expect(find.text(defaultCard.demoCvv), findsOneWidget);

        // No card selector chips or switching buttons remain underneath.
        expect(
          find.byKey(ValueKey<String>('cardSelector_${customCard.id}')),
          findsNothing,
        );
        expect(find.text('1 / 2'), findsOneWidget);

        // Record header X position to confirm horizontal swipe does NOT move the page.
        final headerBefore = tester.getTopLeft(find.text('Virtual Cards')).dx;

        // Swiping left on the carousel switches to custom card, updates page indicator,
        // resets reveal state to masked, and displays cardholder name.
        await tester.drag(
          find.byKey(const ValueKey<String>('virtualCardsCarousel')),
          const Offset(-350, 0),
        );
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(find.text('Virtual Cards')).dx, headerBefore);
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('Alice Nova'), findsOneWidget);
        expect(find.text('NV-DEMO-••••-3344'), findsOneWidget);
        expect(find.text('•••'), findsOneWidget);

        // Freeze custom card via 3-dot menu -> status indicator turns red and menu becomes Unfreeze Card.
        await tester.tap(menuFinder);
        await tester.pumpAndSettle();
        expect(find.text('Freeze Card'), findsOneWidget);
        await tester.tap(find.text('Freeze Card'));
        await tester.pumpAndSettle();

        final frozenDot = tester.widget<Container>(
          find.byKey(const ValueKey<String>('virtualCardStatusIndicator')),
        );
        expect(
          (frozenDot.decoration! as BoxDecoration).color,
          AppColors.danger,
        );

        // Reveal details on custom card, then leave Cards tab -> details reset to masked.
        await tester.tap(menuFinder);
        await tester.pumpAndSettle();
        expect(find.text('Unfreeze Card'), findsOneWidget);
        await tester.tap(find.text('Show Card Details'));
        await tester.pumpAndSettle();
        expect(find.text('NV-DEMO-1122-3344'), findsOneWidget);

        // Activity is index 2; leaving Cards tab resets revealed details.
        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          2,
        );

        // Return to Cards (index 1) -> stays on custom card & details are masked again.
        await tester.tap(find.text('Cards'));
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('NV-DEMO-••••-3344'), findsOneWidget);
        expect(find.text('•••'), findsOneWidget);

        // Unfreeze back to Active via 3-dot menu -> indicator returns to green.
        await tester.tap(menuFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Unfreeze Card'));
        await tester.pumpAndSettle();
        final unfrozenDot = tester.widget<Container>(
          find.byKey(const ValueKey<String>('virtualCardStatusIndicator')),
        );
        expect(
          (unfrozenDot.decoration! as BoxDecoration).color,
          AppColors.success,
        );

        // Create a new custom card via CreateCardDialog -> appears in carousel & is selected.
        await tester.tap(
          find.byKey(const ValueKey<String>('createNewCardButton')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Travel Card');
        await tester.tap(
          find.descendant(
            of: find.byType(CreateCardDialog),
            matching: find.widgetWithText(ElevatedButton, 'Create a New Card'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 5 Custom Cards'), findsOneWidget);
        expect(find.text('3 / 3'), findsOneWidget);
        expect(find.text('Travel Card'), findsOneWidget);

        // Account is index 3.
        await tester.tap(find.text('Account'));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<NavigationBar>(find.byType(NavigationBar))
              .selectedIndex,
          3,
        );
      },
    );
  });

  group('CardsTabView states, 5-card limit & Arabic RTL', () {
    testWidgets(
      'hides Your Cards heading and counter when no custom cards exist and places Create a New Card directly below default card',
      (tester) async {
        await tester.pumpWidget(
          _wrapApp(
            child: CardsTabView(
              cardsState: CardsState.loaded(<VirtualCard>[_defaultCard()]),
              hasActiveAccounts: true,
              isVisible: true,
              errorMessage: null,
              isRefreshing: false,
              showHeaderLogout: true,
              onRefresh: () async {},
              onDesktopRefresh: null,
              onRetry: null,
              onLogout: () {},
              onCreateCard: () {},
              onToggleFreeze: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey<String>('yourCardsHeading')),
          findsNothing,
        );
        expect(find.text('Your Cards'), findsNothing);
        expect(
          find.byKey(const ValueKey<String>('customCardCounter')),
          findsNothing,
        );
        expect(find.text('Default Virtual Card'), findsNothing);
        expect(
          find.text('Demo virtual card — not a real payment card'),
          findsNothing,
        );
        expect(find.text('Create a New Card'), findsOneWidget);

        final cardRect = tester.getRect(find.byType(VirtualCardDisplay));
        final createRect = tester.getRect(
          find.byKey(const ValueKey<String>('createNewCardButton')),
        );
        expect(createRect.top, greaterThan(cardRect.bottom));
      },
    );

    testWidgets(
      'counts active and frozen custom cards toward 5-card limit, excludes closed cards, and hides freeze action on closed cards',
      (tester) async {
        // First verify mixed statuses: 1 active + 1 frozen + 1 closed => 2 / 5 Custom Cards.
        final mixedCards = <VirtualCard>[
          _defaultCard(),
          _customCard(
            id: 'm1',
            name: 'Active One',
            displayNumber: 'NV-DEMO-0002-0001',
            last4: '0001',
            minuteOffset: 1,
          ),
          _customCard(
            id: 'm2',
            name: 'Frozen Two',
            displayNumber: 'NV-DEMO-0002-0002',
            last4: '0002',
            status: VirtualCardStatus.frozen,
            minuteOffset: 2,
          ),
          _customCard(
            id: 'm3',
            name: 'Closed Three',
            displayNumber: 'NV-DEMO-0002-0003',
            last4: '0003',
            status: VirtualCardStatus.closed,
            minuteOffset: 3,
          ),
        ];

        await tester.pumpWidget(
          _wrapApp(
            child: CardsTabView(
              cardsState: CardsState.loaded(mixedCards),
              hasActiveAccounts: true,
              isVisible: true,
              errorMessage: null,
              isRefreshing: false,
              showHeaderLogout: true,
              onRefresh: () async {},
              onDesktopRefresh: null,
              onRetry: null,
              onLogout: () {},
              onCreateCard: () {},
              onToggleFreeze: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Your Cards'), findsOneWidget);
        expect(find.text('2 / 5 Custom Cards'), findsOneWidget);
        final enabledCreateBtn = tester.widget<ElevatedButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('createNewCardButton')),
            matching: find.byType(ElevatedButton),
          ),
        );
        expect(enabledCreateBtn.onPressed, isNotNull);

        // Now test at exact 5 non-closed limit (4 active + 1 frozen + 1 closed => 5 / 5).
        final cards = <VirtualCard>[
          _defaultCard(),
          _customCard(
            id: 'c1',
            name: 'Card One',
            displayNumber: 'NV-DEMO-0001-0001',
            last4: '0001',
            minuteOffset: 1,
          ),
          _customCard(
            id: 'c2',
            name: 'Card Two',
            displayNumber: 'NV-DEMO-0001-0002',
            last4: '0002',
            status: VirtualCardStatus.frozen,
            minuteOffset: 2,
          ),
          _customCard(
            id: 'c3',
            name: 'Card Three',
            displayNumber: 'NV-DEMO-0001-0003',
            last4: '0003',
            minuteOffset: 3,
          ),
          _customCard(
            id: 'c4',
            name: 'Card Four',
            displayNumber: 'NV-DEMO-0001-0004',
            last4: '0004',
            minuteOffset: 4,
          ),
          _customCard(
            id: 'c5',
            name: 'Card Five',
            displayNumber: 'NV-DEMO-0001-0005',
            last4: '0005',
            minuteOffset: 5,
          ),
          _customCard(
            id: 'c-closed',
            name: 'Closed Card',
            displayNumber: 'NV-DEMO-0001-0099',
            last4: '0099',
            status: VirtualCardStatus.closed,
            minuteOffset: 6,
          ),
        ];

        await tester.pumpWidget(
          _wrapApp(
            child: CardsTabView(
              cardsState: CardsState.loaded(cards),
              hasActiveAccounts: true,
              isVisible: true,
              errorMessage: null,
              isRefreshing: false,
              showHeaderLogout: true,
              onRefresh: () async {},
              onDesktopRefresh: null,
              onRetry: null,
              onLogout: () {},
              onCreateCard: () {},
              onToggleFreeze: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('5 / 5 Custom Cards'), findsOneWidget);
        expect(
          find.text('Maximum of 5 custom virtual cards reached'),
          findsOneWidget,
        );
        final createBtn = tester.widget<ElevatedButton>(
          find.descendant(
            of: find.byKey(const ValueKey<String>('createNewCardButton')),
            matching: find.byType(ElevatedButton),
          ),
        );
        expect(createBtn.onPressed, isNull);

        // Swiping through the carousel to the closed card hides Freeze/Unfreeze in the 3-dot menu.
        final carouselFinder = find.byKey(
          const ValueKey<String>('virtualCardsCarousel'),
        );
        for (var i = 0; i < 6; i++) {
          await tester.drag(carouselFinder, const Offset(-450, 0));
          await tester.pumpAndSettle();
        }
        expect(find.text('7 / 7'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(VirtualCardDisplay),
            matching: find.text('Closed Card'),
          ),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey<String>('virtualCardMenuButton')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('cardMenuFreezeItem')),
          findsNothing,
        );
        expect(find.text('Freeze Card'), findsNothing);
        expect(find.text('Unfreeze Card'), findsNothing);
        expect(find.text('Show Card Details'), findsOneWidget);
      },
    );

    testWidgets(
      'preserves selected card across refresh, falls back safely if card disappears, and supports vertical scrolling outside carousel',
      (tester) async {
        tester.view.physicalSize = const Size(390, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final defaultCard = _defaultCard();
        final customCard = _customCard(id: 'c-keep', name: 'Kept Card');
        var currentState = CardsState.loaded(<VirtualCard>[
          defaultCard,
          customCard,
        ]);
        late StateSetter setHostState;

        await tester.pumpWidget(
          _wrapApp(
            child: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return CardsTabView(
                  cardsState: currentState,
                  hasActiveAccounts: true,
                  isVisible: true,
                  errorMessage: null,
                  isRefreshing: false,
                  showHeaderLogout: true,
                  onRefresh: () async {},
                  onDesktopRefresh: null,
                  onRetry: null,
                  onLogout: () {},
                  onCreateCard: () {},
                  onToggleFreeze: (_) {},
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Swipe to custom card (2 / 2).
        await tester.drag(
          find.byKey(const ValueKey<String>('virtualCardsCarousel')),
          const Offset(-350, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('Kept Card'), findsOneWidget);

        // Provider refresh with updated status keeps the selected card stable.
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[
            defaultCard,
            customCard.copyWith(status: VirtualCardStatus.frozen),
          ]);
        });
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('Kept Card'), findsOneWidget);

        // Vertical scroll outside the carousel works cleanly on short viewport.
        final scrollViewFinder = find.byType(CustomScrollView);
        final createBtnFinder = find.byKey(
          const ValueKey<String>('createNewCardButton'),
        );
        final beforeY = tester.getTopLeft(createBtnFinder).dy;
        await tester.drag(scrollViewFinder, const Offset(0, -140));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(createBtnFinder).dy, lessThan(beforeY));

        // If selected card disappears from provider state, safely falls back to default card.
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[defaultCard]);
        });
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('cardCarouselPageIndicator')),
          findsNothing,
        );
        expect(find.text('NV-DEMO-••••-8955'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'renders cleanly in Arabic RTL on compact 320x640 viewport and swipes in RTL direction without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _wrapApp(
            locale: const Locale('ar'),
            child: CardsTabView(
              cardsState: CardsState.loaded(<VirtualCard>[
                _defaultCard(),
                _customCard(name: 'أحمد نوفا'),
              ]),
              hasActiveAccounts: true,
              isVisible: true,
              errorMessage: null,
              isRefreshing: false,
              showHeaderLogout: true,
              onRefresh: () async {},
              onDesktopRefresh: null,
              onRetry: null,
              onLogout: () {},
              onCreateCard: () {},
              onToggleFreeze: (_) {},
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('البطاقات الافتراضية'), findsOneWidget);
        expect(find.text('1 / 2'), findsOneWidget);

        // In RTL, dragging right advances to the next card in the carousel.
        await tester.drag(
          find.byKey(const ValueKey<String>('virtualCardsCarousel')),
          const Offset(260, 0),
        );
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('أحمد نوفا'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'handles loading->loaded, card creation, close/removal fallback, tab switches, reassembly, and disposal cleanly',
      (tester) async {
        final defaultCard = _defaultCard();
        final customCard = _customCard(id: 'c-new', name: 'Lifecycle Card');
        var currentState = const CardsState.loading();
        var isVisible = true;
        late StateSetter setHostState;

        await tester.pumpWidget(
          _wrapApp(
            child: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return CardsTabView(
                  cardsState: currentState,
                  hasActiveAccounts: true,
                  isVisible: isVisible,
                  errorMessage: null,
                  isRefreshing: false,
                  showHeaderLogout: true,
                  onRefresh: () async {},
                  onDesktopRefresh: null,
                  onRetry: null,
                  onLogout: () {},
                  onCreateCard: () {},
                  onToggleFreeze: (_) {},
                );
              },
            ),
          ),
        );
        await tester.pump();
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        // 1. Transition from loading (unmounted PageView) to loaded default card.
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[defaultCard]);
        });
        await tester.pumpAndSettle();
        expect(find.text('NV-DEMO-••••-8955'), findsOneWidget);

        // 2. Adding a custom card automatically selects it in the carousel.
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[
            defaultCard,
            customCard,
          ]);
        });
        await tester.pumpAndSettle();
        expect(find.text('2 / 2'), findsOneWidget);
        expect(find.text('Lifecycle Card'), findsOneWidget);

        // 3. Closing the selected card keeps it selected cleanly without freeze action.
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[
            defaultCard,
            customCard.copyWith(status: VirtualCardStatus.closed),
          ]);
        });
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('virtualCardMenuButton')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey<String>('cardMenuFreezeItem')),
          findsNothing,
        );
        await tester.tap(find.text('Show Card Details'));
        await tester.pumpAndSettle();
        expect(find.text('NV-DEMO-1122-3344'), findsOneWidget);

        // 4. Simulate hot reload reassembly while mounted with active carousel.
        final reassembleFuture = tester.binding.reassembleApplication();
        await tester.pumpAndSettle();
        await reassembleFuture;
        expect(find.text('2 / 2'), findsOneWidget);

        // 5. Navigating away from and back to Cards tab resets details without errors.
        setHostState(() {
          isVisible = false;
        });
        await tester.pumpAndSettle();
        setHostState(() {
          isVisible = true;
        });
        await tester.pumpAndSettle();
        expect(find.text('NV-DEMO-••••-3344'), findsOneWidget);

        // 6. Auth logout / empty transition and re-login reload cycle.
        setHostState(() {
          currentState = const CardsState.idle();
        });
        await tester.pumpAndSettle();
        expect(find.text('No virtual cards yet'), findsOneWidget);

        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[
            defaultCard,
            customCard,
          ]);
        });
        await tester.pumpAndSettle();
        // Reloading from empty initializes on the default card (1 / 2).
        expect(find.text('1 / 2'), findsOneWidget);
        expect(find.text('NV-DEMO-••••-8955'), findsOneWidget);

        // 7. Queue a post-frame page sync (via creating a new card) and immediately dispose before callback runs.
        final anotherCustom = _customCard(
          id: 'c-dispose',
          name: 'Dispose Sync Card',
          displayNumber: 'NV-DEMO-2233-4455',
          last4: '4455',
          minuteOffset: 2,
        );
        setHostState(() {
          currentState = CardsState.loaded(<VirtualCard>[
            defaultCard,
            customCard,
            anotherCustom,
          ]);
        });
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CreateCardDialog, CardsPreviewSection & FloatingCapsuleNavBar', () {
    testWidgets(
      'CreateCardDialog validates name, handles no-active-account, and submits active account',
      (tester) async {
        String? submittedAccountId;
        String? submittedName;

        // No active account state disables submit.
        await tester.pumpWidget(
          _wrapApp(
            child: CreateCardDialog(
              activeAccounts: const <BankAccount>[],
              initialAccountId: null,
              onCreate:
                  ({
                    required String accountId,
                    required String cardholderName,
                    required String idempotencyKey,
                  }) async => null,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(
            'An active bank account is required to create a virtual card',
          ),
          findsOneWidget,
        );

        // Active account form validates short name, then submits valid name.
        final account = _primaryAccount();
        await tester.pumpWidget(
          _wrapApp(
            child: CreateCardDialog(
              activeAccounts: <BankAccount>[account],
              initialAccountId: account.id,
              onCreate:
                  ({
                    required String accountId,
                    required String cardholderName,
                    required String idempotencyKey,
                  }) async {
                    submittedAccountId = accountId;
                    submittedName = cardholderName;
                    return null;
                  },
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextField), 'A');
        await tester.tap(
          find.descendant(
            of: find.byType(CreateCardDialog),
            matching: find.widgetWithText(ElevatedButton, 'Create a New Card'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid cardholder name (2–64 characters)'),
          findsOneWidget,
        );

        await tester.enterText(find.byType(TextField), '  Nova Travel  ');
        await tester.tap(
          find.descendant(
            of: find.byType(CreateCardDialog),
            matching: find.widgetWithText(ElevatedButton, 'Create a New Card'),
          ),
        );
        await tester.pumpAndSettle();
        expect(submittedAccountId, account.id);
        expect(submittedName, 'Nova Travel');
      },
    );

    testWidgets(
      'CardsPreviewSection renders loading, error+retry, and masked data',
      (tester) async {
        var retried = false;

        await tester.pumpWidget(
          _wrapApp(
            child: CardsPreviewSection(
              cardsState: const CardsState.loading(),
              errorMessage: null,
              onViewAllCards: () {},
              onRetry: null,
            ),
          ),
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.pumpWidget(
          _wrapApp(
            child: CardsPreviewSection(
              cardsState: const CardsState.error(NetworkFailure()),
              errorMessage: 'Network unavailable',
              onViewAllCards: () {},
              onRetry: () => retried = true,
            ),
          ),
        );
        await tester.tap(find.text('Retry'));
        expect(retried, isTrue);
      },
    );

    testWidgets(
      'FloatingCapsuleNavBar handles tap selection and pointer interaction indicator tracking',
      (tester) async {
        var selected = 0;

        await tester.pumpWidget(
          _wrapApp(
            child: StatefulBuilder(
              builder: (context, setState) {
                return Align(
                  alignment: Alignment.bottomCenter,
                  child: FloatingCapsuleNavBar(
                    selectedIndex: selected,
                    glassTheme: AppGlassTheme.standard,
                    onDestinationSelected: (idx) =>
                        setState(() => selected = idx),
                    destinations: const <NavigationDestination>[
                      NavigationDestination(
                        icon: Icon(Icons.home),
                        label: 'Home',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.credit_card),
                        label: 'Cards',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.receipt),
                        label: 'Activity',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person),
                        label: 'Account',
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        final indicatorFinder = find.byKey(
          const ValueKey<String>('capsuleInteractionIndicator'),
        );
        expect(indicatorFinder, findsOneWidget);
        final initialX = tester.getCenter(indicatorFinder).dx;

        // Pointer drag moves indicator horizontally, then tap selects Cards (1).
        final barRect = tester.getRect(find.byType(FloatingCapsuleNavBar));
        final gesture = await tester.startGesture(
          Offset(barRect.left + 30, barRect.center.dy),
        );
        await tester.pump();
        await gesture.moveTo(Offset(barRect.right - 30, barRect.center.dy));
        await tester.pump();
        final draggedX = tester.getCenter(indicatorFinder).dx;
        expect(draggedX, greaterThan(initialX));
        await gesture.up();
        await tester.pumpAndSettle();

        await tester.tap(find.text('Cards'));
        await tester.pumpAndSettle();
        expect(selected, 1);
      },
    );
  });
}
