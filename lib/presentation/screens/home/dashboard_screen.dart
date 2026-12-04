import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/backend_mode.dart';
import '../../../app/providers/banking_providers.dart';
import '../../../app/providers/card_providers.dart';
import '../../../app/providers/dashboard_providers.dart';
import '../../../app/providers/locale_provider.dart';
import '../../../app/router/auth_navigation_notifier.dart';
import '../../../core/domain/entities/admin_deposit_receipt.dart';
import '../../../core/domain/entities/bank_account.dart';
import '../../../core/domain/entities/transfer_receipt.dart';
import '../../../core/domain/entities/virtual_card.dart';
import '../../../core/domain/money.dart';
import '../../../core/errors/banking_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/idempotency_key_generator.dart';
import '../../../l10n/l10n.dart';
import '../../layout/breakpoints.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../utils/clipboard_helper.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/floating_capsule_nav_bar.dart';
import 'account_tab_view.dart';
import 'activity_tab_view.dart';
import 'cards_tab_view.dart';
import 'dialogs/admin_deposit_dialog.dart';
import 'dialogs/amount_dialog.dart';
import 'dialogs/create_card_dialog.dart';
import 'dialogs/transfer_dialog.dart';
import 'home_tab_view.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isLoggingOut = false;
  bool _hasNavigatedToLogin = false;
  bool _isRefreshingHome = false;
  bool _isRefreshingCards = false;
  bool _isRefreshingActivity = false;
  bool _isRefreshingAccount = false;
  int _selectedIndex = 0;

  void _clearDashboardState() {
    if (!mounted) return;
    ref.read(transactionHistoryProvider.notifier).clear();
    ref.read(cardsProvider.notifier).clear();
    ref.read(activeAccountsProvider.notifier).clear();
    ref.read(accountDashboardProvider.notifier).clear();
    ref.read(adminCapabilityProvider.notifier).clear();
  }

  bool _handleSessionExpiration(BankingFailure failure) {
    if (!mounted || _hasNavigatedToLogin) return true;

    if (failure is UnauthenticatedFailure) {
      _hasNavigatedToLogin = true;
      _clearDashboardState();
      _showMessage(_mapFailureMessage(failure));
      ref
          .read(authNavigationProvider.notifier)
          .markUnauthenticated(hasRegisteredUsers: true);
      return true;
    }

    return false;
  }

  Future<void> _reloadAfterMutation(String previousAccountId) async {
    await ref.read(accountDashboardProvider.notifier).refresh();
    if (!mounted) return;
    final currentAccountId = ref.read(accountDashboardProvider).account?.id;
    if (currentAccountId != null && currentAccountId == previousAccountId) {
      await ref.read(transactionHistoryProvider.notifier).refresh();
    }
  }

  Future<void> _refreshHome() async {
    await ref.read(accountDashboardProvider.notifier).refresh();
    if (!mounted) return;
    if (ref.read(accountDashboardProvider).account != null) {
      await Future.wait<void>(<Future<void>>[
        ref.read(transactionHistoryProvider.notifier).refresh(),
        ref.read(cardsProvider.notifier).refresh(),
      ]);
    }
  }

  Future<void> _triggerDesktopCardsRefresh() async {
    if (_isRefreshingCards) return;
    setState(() => _isRefreshingCards = true);
    try {
      await Future.wait<void>(<Future<void>>[
        ref.read(cardsProvider.notifier).refresh(),
        ref.read(activeAccountsProvider.notifier).refresh(),
      ]);
    } finally {
      if (mounted) {
        setState(() => _isRefreshingCards = false);
      }
    }
  }

  Future<void> _triggerDesktopHomeRefresh() async {
    if (_isRefreshingHome) return;
    setState(() => _isRefreshingHome = true);
    try {
      await _refreshHome();
    } finally {
      if (mounted) {
        setState(() => _isRefreshingHome = false);
      }
    }
  }

  Future<void> _triggerDesktopActivityRefresh() async {
    if (_isRefreshingActivity) return;
    setState(() => _isRefreshingActivity = true);
    try {
      await ref.read(transactionHistoryProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() => _isRefreshingActivity = false);
      }
    }
  }

  Future<void> _triggerDesktopAccountRefresh() async {
    if (_isRefreshingAccount) return;
    setState(() => _isRefreshingAccount = true);
    try {
      await ref.read(accountDashboardProvider.notifier).refresh();
    } finally {
      if (mounted) {
        setState(() => _isRefreshingAccount = false);
      }
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut || _hasNavigatedToLogin) return;
    _isLoggingOut = true;

    try {
      final result = await ref.read(authRepositoryProvider).logout();

      if (!mounted || _hasNavigatedToLogin) return;

      switch (result) {
        case Success<void>():
          _hasNavigatedToLogin = true;
          _clearDashboardState();
          ref
              .read(authNavigationProvider.notifier)
              .markUnauthenticated(hasRegisteredUsers: true);
        case Failure<void>(:final failure):
          _showMessage(_mapFailureMessage(failure));
      }
    } finally {
      _isLoggingOut = false;
    }
  }

  Future<void> _showAmountDialog({
    required String title,
    required bool isDeposit,
  }) async {
    if (isDeposit && ref.read(backendModeProvider) == BackendMode.remote) {
      return;
    }

    final accountState = ref.read(accountDashboardProvider);
    final currentAccount = accountState.account;
    if (currentAccount == null) {
      final errorMessage = accountState.failure != null
          ? _mapFailureMessage(accountState.failure!)
          : context.l10n.accountUnavailable;
      _showMessage(errorMessage);
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AmountDialog(
          title: title,
          availableBalance: isDeposit
              ? null
              : currentAccount.balance.toString(),
          onConfirm: (rawText, idempotencyKey) async {
            final parsedAmount = Money.tryParseMajorUnits(
              rawText,
              currencyCode: currentAccount.balance.currencyCode,
              fractionalDigits: currentAccount.balance.fractionalDigits,
            );

            if (parsedAmount == null || !parsedAmount.isPositive) {
              return context.l10n.errorEnterValidAmount;
            }

            final accountRepo = ref.read(accountRepositoryProvider);
            final result = isDeposit
                ? await accountRepo.deposit(
                    amount: parsedAmount,
                    idempotencyKey: idempotencyKey,
                  )
                : await accountRepo.withdraw(
                    amount: parsedAmount,
                    idempotencyKey: idempotencyKey,
                  );

            switch (result) {
              case Success<BankAccount>():
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (!mounted) return null;
                await _reloadAfterMutation(currentAccount.id);
                if (!mounted) return null;
                final l10n = context.l10n;
                _showMessage(
                  isDeposit
                      ? l10n.depositSuccess(parsedAmount.toString())
                      : l10n.withdrawSuccess(parsedAmount.toString()),
                );
                return null;
              case Failure<BankAccount>(:final failure):
                if (failure is UnauthenticatedFailure) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (mounted) {
                    _handleSessionExpiration(failure);
                  }
                  return null;
                }
                if (!mounted) return null;
                return _mapFailureMessage(failure);
            }
          },
        );
      },
    );
  }

  Future<void> _showAdminDepositDialog() async {
    if (ref.read(backendModeProvider) != BackendMode.remote ||
        !ref.read(adminCapabilityProvider).isAdmin) {
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AdminDepositDialog(
          onSubmit:
              (rawTargetAccountNumber, rawAmountText, idempotencyKey) async {
                final targetAccountNumber = rawTargetAccountNumber
                    .trim()
                    .toUpperCase();
                final parsedAmount = Money.tryParseMajorUnits(
                  rawAmountText.trim(),
                  currencyCode: 'USD',
                  fractionalDigits: 2,
                );

                if (targetAccountNumber.isEmpty ||
                    parsedAmount == null ||
                    !parsedAmount.isPositive) {
                  return context.l10n.errorEnterValidData;
                }

                final result = await ref
                    .read(accountRepositoryProvider)
                    .adminDeposit(
                      targetAccountNumber: targetAccountNumber,
                      amount: parsedAmount,
                      idempotencyKey: idempotencyKey,
                    );

                switch (result) {
                  case Success<AdminDepositReceipt>(:final value):
                    if (dialogContext.mounted) {
                      Navigator.pop(dialogContext);
                    }
                    if (!mounted) return null;
                    _showMessage(
                      context.l10n.adminDepositSuccess(
                        value.amount.toString(),
                        value.accountNumber,
                      ),
                    );
                    final currentAccount = ref
                        .read(accountDashboardProvider)
                        .account;
                    if (currentAccount != null &&
                        currentAccount.accountNumber.toUpperCase() ==
                            value.accountNumber.toUpperCase()) {
                      await _reloadAfterMutation(currentAccount.id);
                    }
                    return null;
                  case Failure<AdminDepositReceipt>(:final failure):
                    if (failure is UnauthenticatedFailure) {
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      if (mounted) {
                        _handleSessionExpiration(failure);
                      }
                      return null;
                    }
                    if (!mounted) return null;
                    return _mapFailureMessage(failure);
                }
              },
        );
      },
    );
  }

  Future<void> _showTransferDialog() async {
    final accountState = ref.read(accountDashboardProvider);
    final currentAccount = accountState.account;
    if (currentAccount == null) {
      final errorMessage = accountState.failure != null
          ? _mapFailureMessage(accountState.failure!)
          : context.l10n.accountUnavailable;
      _showMessage(errorMessage);
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return TransferDialog(
          availableBalance: currentAccount.balance.toString(),
          currencyCode: currentAccount.balance.currencyCode,
          fractionalDigits: currentAccount.balance.fractionalDigits,
          onSend: (rawRecipientId, rawAmountText, idempotencyKey) async {
            final recipientAccountId = rawRecipientId.trim();
            final parsedAmount = Money.tryParseMajorUnits(
              rawAmountText.trim(),
              currencyCode: currentAccount.balance.currencyCode,
              fractionalDigits: currentAccount.balance.fractionalDigits,
            );

            if (recipientAccountId.isEmpty ||
                parsedAmount == null ||
                !parsedAmount.isPositive) {
              return context.l10n.errorEnterValidData;
            }

            final result = await ref
                .read(accountRepositoryProvider)
                .transfer(
                  recipientAccountId: recipientAccountId,
                  amount: parsedAmount,
                  idempotencyKey: idempotencyKey,
                );

            switch (result) {
              case Success<TransferReceipt>(:final value):
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (!mounted) return null;
                await _reloadAfterMutation(currentAccount.id);
                if (!mounted) return null;
                _showMessage(
                  context.l10n.transferSuccess(
                    value.amount.toString(),
                    value.recipientAccountNumber,
                  ),
                );
                return null;
              case Failure<TransferReceipt>(:final failure):
                if (failure is UnauthenticatedFailure) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (mounted) {
                    _handleSessionExpiration(failure);
                  }
                  return null;
                }
                if (!mounted) return null;
                return _mapFailureMessage(failure);
            }
          },
        );
      },
    );
  }

  String _mapFailureMessage(BankingFailure failure) {
    return BankingFailureMessageMapper.forDashboard(
      failure,
      l10n: context.l10n,
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyAccountNumber(String accountNumber) async {
    await copyAccountNumberToClipboard(context, accountNumber);
  }

  Future<void> _showCreateCardDialog() async {
    final activeState = ref.read(activeAccountsProvider);
    final created = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return CreateCardDialog(
          activeAccounts: activeState.accounts,
          initialAccountId: activeState.defaultSelectedAccountId,
          onCreate:
              ({
                required String accountId,
                required String cardholderName,
                required String idempotencyKey,
              }) async {
                final result = await ref
                    .read(cardsProvider.notifier)
                    .createCustomCard(
                      accountId: accountId,
                      cardholderName: cardholderName,
                      idempotencyKey: idempotencyKey,
                    );
                if (!mounted) return null;
                switch (result) {
                  case Success<VirtualCard>():
                    return null;
                  case Failure<VirtualCard>(:final failure):
                    if (_handleSessionExpiration(failure)) {
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop(false);
                      }
                      return null;
                    }
                    return _mapFailureMessage(failure);
                }
              },
        );
      },
    );
    if (created == true && mounted) {
      _showMessage(context.l10n.cardCreatedSuccess);
    }
  }

  Future<void> _onToggleCardFreeze(VirtualCard card) async {
    if (card.status == VirtualCardStatus.closed) return;
    final nextStatus = card.status == VirtualCardStatus.frozen
        ? VirtualCardStatus.active
        : VirtualCardStatus.frozen;

    final result = await ref
        .read(cardsProvider.notifier)
        .setCardStatus(
          cardId: card.id,
          status: nextStatus,
          idempotencyKey: IdempotencyKeyGenerator.generate(),
        );
    if (!mounted) return;
    switch (result) {
      case Success<VirtualCard>(:final value):
        _showMessage(
          value.status == VirtualCardStatus.frozen
              ? context.l10n.cardFrozenSuccess
              : context.l10n.cardUnfrozenSuccess,
        );
      case Failure<VirtualCard>(:final failure):
        if (_handleSessionExpiration(failure)) return;
        _showMessage(_mapFailureMessage(failure));
    }
  }

  Widget _buildNavigationRail({
    required AppLocalizations l10n,
    required AppGlassTheme glassTheme,
    required ScreenSizeClass sizeClass,
    required bool isRtl,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.glassSurfaceElevated,
        border: BorderDirectional(
          end: BorderSide(color: glassTheme.glassBorder),
        ),
      ),
      child: SafeArea(
        left: !isRtl,
        right: isRtl,
        child: NavigationRail(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (index) {
            setState(() {
              _selectedIndex = index;
            });
          },
          backgroundColor: Colors.transparent,
          indicatorColor: AppColors.neonLime,
          useIndicator: true,
          minWidth: sizeClass.isMedium
              ? ResponsiveBreakpoints.mediumRailWidth
              : ResponsiveBreakpoints.expandedRailWidth,
          labelType: sizeClass.showsAllRailLabels
              ? NavigationRailLabelType.all
              : NavigationRailLabelType.selected,
          selectedLabelTextStyle: AppTextStyles.caption.copyWith(
            color: AppColors.neonLime,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelTextStyle: AppTextStyles.caption.copyWith(
            color: AppColors.textSecondary,
          ),
          trailing: sizeClass.placesLogoutInRail
              ? Expanded(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: IconButton(
                        key: const ValueKey<String>('railLogoutButton'),
                        icon: const Icon(Icons.logout),
                        color: AppColors.textPrimary,
                        tooltip: l10n.logout,
                        onPressed: _logout,
                      ),
                    ),
                  ),
                )
              : null,
          destinations: <NavigationRailDestination>[
            NavigationRailDestination(
              icon: const Icon(Icons.home_outlined, color: AppColors.textMuted),
              selectedIcon: const Icon(
                Icons.home_rounded,
                color: AppColors.navy,
              ),
              label: Text(l10n.navHome),
            ),
            NavigationRailDestination(
              icon: const Icon(
                Icons.credit_card_outlined,
                color: AppColors.textMuted,
              ),
              selectedIcon: const Icon(
                Icons.credit_card_rounded,
                color: AppColors.navy,
              ),
              label: Text(l10n.navCards),
            ),
            NavigationRailDestination(
              icon: const Icon(
                Icons.receipt_long_rounded,
                color: AppColors.textMuted,
              ),
              selectedIcon: const Icon(
                Icons.receipt_long_rounded,
                color: AppColors.navy,
              ),
              label: Text(l10n.navActivity),
            ),
            NavigationRailDestination(
              icon: const Icon(
                Icons.person_outline_rounded,
                color: AppColors.textMuted,
              ),
              selectedIcon: const Icon(
                Icons.person_rounded,
                color: AppColors.navy,
              ),
              label: Text(l10n.navAccount),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavigationBar({
    required AppLocalizations l10n,
    required AppGlassTheme glassTheme,
  }) {
    return FloatingCapsuleNavBar(
      selectedIndex: _selectedIndex,
      glassTheme: glassTheme,
      onDestinationSelected: (index) {
        setState(() {
          _selectedIndex = index;
        });
      },
      destinations: <NavigationDestination>[
        NavigationDestination(
          icon: const Icon(Icons.home_outlined, color: AppColors.textMuted),
          selectedIcon: const Icon(Icons.home_rounded, color: AppColors.navy),
          label: l10n.navHome,
        ),
        NavigationDestination(
          icon: const Icon(
            Icons.credit_card_outlined,
            color: AppColors.textMuted,
          ),
          selectedIcon: const Icon(
            Icons.credit_card_rounded,
            color: AppColors.navy,
          ),
          label: l10n.navCards,
        ),
        NavigationDestination(
          icon: const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.textMuted,
          ),
          selectedIcon: const Icon(
            Icons.receipt_long_rounded,
            color: AppColors.navy,
          ),
          label: l10n.navActivity,
        ),
        NavigationDestination(
          icon: const Icon(
            Icons.person_outline_rounded,
            color: AppColors.textMuted,
          ),
          selectedIcon: const Icon(Icons.person_rounded, color: AppColors.navy),
          label: l10n.navAccount,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    ref.listen<BankingFailure?>(
      accountDashboardProvider.select((state) => state.failure),
      (previous, next) {
        if (next == null || next == previous) return;
        if (_handleSessionExpiration(next)) return;
        if (ref.read(accountDashboardProvider).hasNoAccount) {
          _showMessage(_mapFailureMessage(next));
        }
      },
    );

    ref.listen<BankingFailure?>(
      transactionHistoryProvider.select(
        (state) => state.initialFailure ?? state.paginationFailure,
      ),
      (previous, next) {
        if (next == null || next == previous) return;
        if (_handleSessionExpiration(next)) return;
        if (ref.read(transactionHistoryProvider).initialFailure != null) {
          _showMessage(_mapFailureMessage(next));
        }
      },
    );

    ref.listen<BankingFailure?>(
      cardsProvider.select((state) => state.failure),
      (previous, next) {
        if (next == null || next == previous) return;
        _handleSessionExpiration(next);
      },
    );

    final backendMode = ref.watch(backendModeProvider);
    final accountState = ref.watch(accountDashboardProvider);
    final txState = ref.watch(transactionHistoryProvider);
    final cardsState = ref.watch(cardsProvider);
    final activeAccountsState = ref.watch(activeAccountsProvider);
    final adminState = ref.watch(adminCapabilityProvider);
    final selectedLocale = ref.watch(appLocaleProvider);
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    final accountErrorMessage = accountState.failure != null
        ? _mapFailureMessage(accountState.failure!)
        : null;
    final cardsErrorMessage = cardsState.failure != null
        ? _mapFailureMessage(cardsState.failure!)
        : null;
    final txInitialErrorMessage = txState.initialFailure != null
        ? _mapFailureMessage(txState.initialFailure!)
        : null;
    final txPaginationErrorMessage = txState.paginationFailure != null
        ? _mapFailureMessage(txState.paginationFailure!)
        : null;

    final sizeClass = ResponsiveBreakpoints.of(context);
    final useRail = sizeClass.usesNavigationRail;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: Row(
          children: <Widget>[
            if (useRail)
              _buildNavigationRail(
                l10n: l10n,
                glassTheme: glassTheme,
                sizeClass: sizeClass,
                isRtl: isRtl,
              ),
            Expanded(
              key: const ValueKey<String>('dashboardTabBody'),
              child: IndexedStack(
                index: _selectedIndex,
                children: <Widget>[
                  HomeTabView(
                    backendMode: backendMode,
                    account: accountState.account,
                    isAccountLoading: accountState.isLoading,
                    hasNoAccount: accountState.hasNoAccount,
                    isProvisioning: accountState.isProvisioning,
                    accountErrorMessage: accountErrorMessage,
                    transactions: txState.items,
                    isTransactionsLoading: txState.isInitialLoading,
                    transactionsErrorMessage: txInitialErrorMessage,
                    isAdmin: adminState.isAdmin,
                    isRefreshing: _isRefreshingHome,
                    showHeaderLogout: !sizeClass.placesLogoutInRail,
                    sizeClass: sizeClass,
                    onRefresh: _refreshHome,
                    onDesktopRefresh: _triggerDesktopHomeRefresh,
                    onLogout: _logout,
                    onRetryAccount: accountState.failure != null
                        ? () {
                            ref
                                .read(accountDashboardProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                    onProvisionAccount: accountState.hasNoAccount
                        ? () {
                            ref
                                .read(accountDashboardProvider.notifier)
                                .provisionPrimaryAccount();
                          }
                        : null,
                    onCopyAccountNumber: accountState.account != null
                        ? () => _copyAccountNumber(
                            accountState.account!.accountNumber,
                          )
                        : null,
                    onRetryTransactions: txState.initialFailure != null
                        ? () {
                            ref
                                .read(transactionHistoryProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                    onDeposit: () {
                      _showAmountDialog(title: l10n.deposit, isDeposit: true);
                    },
                    onAdminDeposit: _showAdminDepositDialog,
                    onWithdraw: () {
                      _showAmountDialog(title: l10n.withdraw, isDeposit: false);
                    },
                    onTransfer: _showTransferDialog,
                    onSeeAll: () {
                      setState(() {
                        _selectedIndex = 2;
                      });
                    },
                    cardsState: cardsState,
                    cardsErrorMessage: cardsErrorMessage,
                    onViewAllCards: () {
                      setState(() {
                        _selectedIndex = 1;
                      });
                    },
                    onRetryCards: cardsState.failure != null
                        ? () {
                            ref
                                .read(cardsProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                  ),
                  CardsTabView(
                    cardsState: cardsState,
                    hasActiveAccounts: activeAccountsState.hasActiveAccounts,
                    isVisible: _selectedIndex == 1,
                    errorMessage: cardsErrorMessage,
                    isRefreshing: _isRefreshingCards,
                    showHeaderLogout: !sizeClass.placesLogoutInRail,
                    onRefresh: () async {
                      await Future.wait<void>(<Future<void>>[
                        ref.read(cardsProvider.notifier).refresh(),
                        ref.read(activeAccountsProvider.notifier).refresh(),
                      ]);
                    },
                    onDesktopRefresh: _triggerDesktopCardsRefresh,
                    onRetry: cardsState.failure != null
                        ? () {
                            ref
                                .read(cardsProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                    onLogout: _logout,
                    onCreateCard: _showCreateCardDialog,
                    onToggleFreeze: _onToggleCardFreeze,
                  ),
                  ActivityTabView(
                    transactions: txState.items,
                    isLoading:
                        accountState.isLoading || txState.isInitialLoading,
                    errorMessage: txInitialErrorMessage,
                    onRetry: txState.initialFailure != null
                        ? () {
                            ref
                                .read(transactionHistoryProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                    onRefresh: () {
                      return ref
                          .read(transactionHistoryProvider.notifier)
                          .refresh();
                    },
                    onDesktopRefresh: _triggerDesktopActivityRefresh,
                    isRefreshing: _isRefreshingActivity,
                    showHeaderLogout: !sizeClass.placesLogoutInRail,
                    hasMore: txState.hasMore,
                    isLoadingMore: txState.isLoadingMore,
                    paginationErrorMessage: txPaginationErrorMessage,
                    onLoadMore: txState.hasMore
                        ? () {
                            ref
                                .read(transactionHistoryProvider.notifier)
                                .loadNextPage();
                          }
                        : null,
                    onLogout: _logout,
                  ),
                  AccountTabView(
                    account: accountState.account,
                    isLoading: accountState.isLoading,
                    hasNoAccount: accountState.hasNoAccount,
                    isProvisioning: accountState.isProvisioning,
                    errorMessage: accountErrorMessage,
                    onRetry: accountState.failure != null
                        ? () {
                            ref
                                .read(accountDashboardProvider.notifier)
                                .refresh(showLoadingSpinner: true);
                          }
                        : null,
                    onRefresh: () {
                      return ref
                          .read(accountDashboardProvider.notifier)
                          .refresh();
                    },
                    onDesktopRefresh: _triggerDesktopAccountRefresh,
                    isRefreshing: _isRefreshingAccount,
                    showHeaderLogout: !sizeClass.placesLogoutInRail,
                    onProvisionAccount: accountState.hasNoAccount
                        ? () {
                            ref
                                .read(accountDashboardProvider.notifier)
                                .provisionPrimaryAccount();
                          }
                        : null,
                    onCopyAccountNumber: accountState.account != null
                        ? () => _copyAccountNumber(
                            accountState.account!.accountNumber,
                          )
                        : null,
                    onLogout: _logout,
                    selectedLocale: selectedLocale,
                    onLocaleChanged: (locale) {
                      ref.read(appLocaleProvider.notifier).setLocale(locale);
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: useRail
          ? null
          : _buildNavigationBar(l10n: l10n, glassTheme: glassTheme),
    );
  }
}
