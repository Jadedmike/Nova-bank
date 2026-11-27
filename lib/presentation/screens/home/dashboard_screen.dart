import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/backend_mode.dart';
import '../../../app/providers/banking_providers.dart';
import '../../../app/providers/dashboard_providers.dart';
import '../../../core/domain/entities/admin_deposit_receipt.dart';
import '../../../core/domain/entities/bank_account.dart';
import '../../../core/domain/entities/transfer_receipt.dart';
import '../../../core/domain/money.dart';
import '../../../core/errors/banking_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/idempotency_key_generator.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../utils/clipboard_helper.dart';
import '../../widgets/action_tile_button.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/balance_hero_card.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/transaction_list_tile.dart';
import '../auth/login_screen.dart';
import 'account_tab_view.dart';
import 'activity_tab_view.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  bool _isLoggingOut = false;
  bool _hasNavigatedToLogin = false;
  int _selectedIndex = 0;

  void _clearDashboardState() {
    if (!mounted) return;
    ref.read(transactionHistoryProvider.notifier).clear();
    ref.read(accountDashboardProvider.notifier).clear();
    ref.read(adminCapabilityProvider.notifier).clear();
  }

  bool _handleSessionExpiration(BankingFailure failure) {
    if (!mounted || _hasNavigatedToLogin) return true;

    if (failure is UnauthenticatedFailure) {
      _hasNavigatedToLogin = true;
      _clearDashboardState();
      _showMessage(_mapFailureMessage(failure));
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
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
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const LoginScreen()),
          );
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
          : 'Account unavailable';
      _showMessage(errorMessage);
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _AmountDialog(
          title: title,
          onConfirm: (rawText, idempotencyKey) async {
            final parsedAmount = Money.tryParseMajorUnits(
              rawText,
              currencyCode: currentAccount.balance.currencyCode,
              fractionalDigits: currentAccount.balance.fractionalDigits,
            );

            if (parsedAmount == null || !parsedAmount.isPositive) {
              _showMessage('Enter valid amount');
              return;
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
                if (!mounted) return;
                await _reloadAfterMutation(currentAccount.id);
              case Failure<BankAccount>(:final failure):
                if (failure is UnauthenticatedFailure) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (!mounted) return;
                  _handleSessionExpiration(failure);
                  return;
                }
                if (!mounted) return;
                _showMessage(_mapFailureMessage(failure));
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
        return _AdminDepositDialog(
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
                  _showMessage('Enter valid data');
                  return;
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
                    if (!mounted) return;
                    _showMessage(
                      'Deposited ${value.amount} to ${value.accountNumber}',
                    );
                    final currentAccount = ref
                        .read(accountDashboardProvider)
                        .account;
                    if (currentAccount != null &&
                        currentAccount.accountNumber.toUpperCase() ==
                            value.accountNumber.toUpperCase()) {
                      await _reloadAfterMutation(currentAccount.id);
                    }
                  case Failure<AdminDepositReceipt>(:final failure):
                    if (failure is UnauthenticatedFailure) {
                      if (dialogContext.mounted) {
                        Navigator.pop(dialogContext);
                      }
                      if (!mounted) return;
                      _handleSessionExpiration(failure);
                      return;
                    }
                    if (!mounted) return;
                    _showMessage(_mapFailureMessage(failure));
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
          : 'Account unavailable';
      _showMessage(errorMessage);
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return _TransferDialog(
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
              _showMessage('Enter valid data');
              return;
            }

            final result = await ref
                .read(accountRepositoryProvider)
                .transfer(
                  recipientAccountId: recipientAccountId,
                  amount: parsedAmount,
                  idempotencyKey: idempotencyKey,
                );

            switch (result) {
              case Success<TransferReceipt>():
                if (dialogContext.mounted) {
                  Navigator.pop(dialogContext);
                }
                if (!mounted) return;
                await _reloadAfterMutation(currentAccount.id);
              case Failure<TransferReceipt>(:final failure):
                if (failure is UnauthenticatedFailure) {
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  if (!mounted) return;
                  _handleSessionExpiration(failure);
                  return;
                }
                if (!mounted) return;
                _showMessage(_mapFailureMessage(failure));
            }
          },
        );
      },
    );
  }

  String _mapFailureMessage(BankingFailure failure) {
    return BankingFailureMessageMapper.forDashboard(failure);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copyAccountNumber(String accountNumber) async {
    await copyAccountNumberToClipboard(context, accountNumber);
  }

  Widget _buildHeader({required String title, required String subtitle}) {
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        GlassContainer(
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(14),
          borderColor: glassTheme.glassHighlightBorder,
          child: const Icon(
            Icons.account_balance_rounded,
            color: AppColors.primary,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: AppTextStyles.appTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.bodySecondary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        GlassContainer(
          borderRadius: BorderRadius.circular(14),
          borderColor: glassTheme.glassHighlightBorder,
          child: IconButton(
            icon: const Icon(Icons.logout),
            color: AppColors.textPrimary,
            tooltip: 'Logout',
            onPressed: _logout,
          ),
        ),
      ],
    );
  }

  Widget _buildTransactionsSliver({
    required AccountDashboardState accountState,
    required TransactionHistoryState txState,
  }) {
    if (accountState.isLoading || txState.isInitialLoading) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (txState.initialFailure != null && txState.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  size: 28,
                  color: AppColors.danger,
                ),
                const SizedBox(height: 12),
                Text(
                  _mapFailureMessage(txState.initialFailure!),
                  style: AppTextStyles.bodySecondary.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () {
                    ref
                        .read(transactionHistoryProvider.notifier)
                        .refresh(showLoadingSpinner: true);
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (txState.items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(
                    Icons.receipt_long_outlined,
                    size: 28,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'No transactions yet',
                  style: AppTextStyles.bodySecondary,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      sliver: SliverList.builder(
        itemCount: txState.items.length,
        itemBuilder: (context, index) {
          return TransactionListTile(transaction: txState.items[index]);
        },
      ),
    );
  }

  Widget _buildHomeTab({
    required BackendMode backendMode,
    required AccountDashboardState accountState,
    required TransactionHistoryState txState,
    required AdminCapabilityState adminState,
  }) {
    final currentAccount = accountState.account;
    final isRemoteMode = backendMode == BackendMode.remote;
    final isInactiveAccount =
        currentAccount != null &&
        currentAccount.status != BankAccountStatus.active;
    final customerActionsDisabled = isRemoteMode
        ? (currentAccount == null || isInactiveAccount)
        : isInactiveAccount;
    final customerDisabledTooltip = currentAccount == null
        ? 'Account unavailable'
        : 'Account is ${currentAccount.status.name}';

    final bool depositDisabled = isRemoteMode
        ? !adminState.isAdmin
        : isInactiveAccount;
    final String? depositTooltip = isRemoteMode
        ? (adminState.isAdmin ? 'Admin Deposit' : 'Admin only in Remote Mode')
        : (isInactiveAccount ? customerDisabledTooltip : null);

    final accountErrorMessage = accountState.failure != null
        ? _mapFailureMessage(accountState.failure!)
        : null;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SizedBox(height: 16),
                  _buildHeader(title: 'Nova Bank', subtitle: 'Welcome back'),
                  const SizedBox(height: 24),
                  BalanceHeroCard(
                    account: currentAccount,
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
                    onProvisionAccount: accountState.hasNoAccount
                        ? () {
                            ref
                                .read(accountDashboardProvider.notifier)
                                .provisionPrimaryAccount();
                          }
                        : null,
                    onCopyAccountNumber: currentAccount != null
                        ? () => _copyAccountNumber(currentAccount.accountNumber)
                        : null,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ActionTileButton(
                          title: 'Deposit',
                          icon: Icons.arrow_downward_rounded,
                          tooltip: depositTooltip,
                          onTap: depositDisabled
                              ? null
                              : (isRemoteMode
                                    ? _showAdminDepositDialog
                                    : () {
                                        _showAmountDialog(
                                          title: 'Deposit',
                                          isDeposit: true,
                                        );
                                      }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ActionTileButton(
                          title: 'Withdraw',
                          icon: Icons.arrow_upward_rounded,
                          tooltip: customerActionsDisabled
                              ? customerDisabledTooltip
                              : null,
                          onTap: customerActionsDisabled
                              ? null
                              : () {
                                  _showAmountDialog(
                                    title: 'Withdraw',
                                    isDeposit: false,
                                  );
                                },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ActionTileButton(
                          title: 'Transfer',
                          icon: Icons.swap_horiz_rounded,
                          tooltip: customerActionsDisabled
                              ? customerDisabledTooltip
                              : null,
                          onTap: customerActionsDisabled
                              ? null
                              : _showTransferDialog,
                        ),
                      ),
                    ],
                  ),
                  if (isRemoteMode && !adminState.isAdmin) ...<Widget>[
                    const SizedBox(height: 12),
                    Text(
                      'Deposits in Remote Mode are restricted to administrators.',
                      style: AppTextStyles.caption,
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text(
                    'Recent Transactions',
                    style: AppTextStyles.sectionTitle,
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
          _buildTransactionsSliver(
            accountState: accountState,
            txState: txState,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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

    final backendMode = ref.watch(backendModeProvider);
    final accountState = ref.watch(accountDashboardProvider);
    final txState = ref.watch(transactionHistoryProvider);
    final adminState = ref.watch(adminCapabilityProvider);
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    final accountErrorMessage = accountState.failure != null
        ? _mapFailureMessage(accountState.failure!)
        : null;
    final txInitialErrorMessage = txState.initialFailure != null
        ? _mapFailureMessage(txState.initialFailure!)
        : null;
    final txPaginationErrorMessage = txState.paginationFailure != null
        ? _mapFailureMessage(txState.paginationFailure!)
        : null;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: IndexedStack(
          index: _selectedIndex,
          children: <Widget>[
            _buildHomeTab(
              backendMode: backendMode,
              accountState: accountState,
              txState: txState,
              adminState: adminState,
            ),
            ActivityTabView(
              transactions: txState.items,
              isLoading: accountState.isLoading || txState.isInitialLoading,
              errorMessage: txInitialErrorMessage,
              onRetry: txState.initialFailure != null
                  ? () {
                      ref
                          .read(transactionHistoryProvider.notifier)
                          .refresh(showLoadingSpinner: true);
                    }
                  : null,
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
              onProvisionAccount: accountState.hasNoAccount
                  ? () {
                      ref
                          .read(accountDashboardProvider.notifier)
                          .provisionPrimaryAccount();
                    }
                  : null,
              onCopyAccountNumber: accountState.account != null
                  ? () =>
                        _copyAccountNumber(accountState.account!.accountNumber)
                  : null,
              onLogout: _logout,
            ),
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.glassSurfaceElevated,
          border: Border(top: BorderSide(color: glassTheme.glassBorder)),
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            backgroundColor: Colors.transparent,
            indicatorColor: AppColors.secondary,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            onDestinationSelected: (index) {
              setState(() {
                _selectedIndex = index;
              });
            },
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.home_outlined, color: AppColors.textSecondary),
                selectedIcon: Icon(
                  Icons.home_rounded,
                  color: AppColors.onSecondary,
                ),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(
                  Icons.receipt_long_rounded,
                  color: AppColors.textSecondary,
                ),
                selectedIcon: Icon(
                  Icons.receipt_long_rounded,
                  color: AppColors.onSecondary,
                ),
                label: 'Activity',
              ),
              NavigationDestination(
                icon: Icon(
                  Icons.person_outline_rounded,
                  color: AppColors.textSecondary,
                ),
                selectedIcon: Icon(
                  Icons.person_rounded,
                  color: AppColors.onSecondary,
                ),
                label: 'Account',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AmountDialog extends StatefulWidget {
  final String title;
  final Future<void> Function(String rawAmount, String idempotencyKey)
  onConfirm;

  const _AmountDialog({required this.title, required this.onConfirm});

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final TextEditingController _controller;
  late final String _idempotencyKey;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleConfirm() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
    });
    try {
      await widget.onConfirm(_controller.text, _idempotencyKey);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title, style: AppTextStyles.sectionTitle),
      content: SingleChildScrollView(
        child: TextField(
          controller: _controller,
          enabled: !_isSubmitting,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: AppTextStyles.body,
          decoration: const InputDecoration(
            hintText: 'Enter amount',
            fillColor: AppColors.background,
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: AppTextStyles.bodySecondary),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _handleConfirm,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_isSubmitting) ...<Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              const Text('Confirm'),
            ],
          ),
        ),
      ],
    );
  }
}

class _TransferDialog extends StatefulWidget {
  final Future<void> Function(
    String rawRecipientId,
    String rawAmount,
    String idempotencyKey,
  )
  onSend;

  const _TransferDialog({required this.onSend});

  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  late final TextEditingController _accountController;
  late final TextEditingController _amountController;
  late final String _idempotencyKey;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _accountController = TextEditingController();
    _amountController = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _handleSend() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
    });
    try {
      await widget.onSend(
        _accountController.text,
        _amountController.text,
        _idempotencyKey,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Transfer', style: AppTextStyles.sectionTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _accountController,
              enabled: !_isSubmitting,
              style: AppTextStyles.body,
              decoration: const InputDecoration(
                hintText: 'Recipient Account Number (NB-...)',
                fillColor: AppColors.background,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: AppTextStyles.body,
              decoration: const InputDecoration(
                hintText: 'Amount',
                fillColor: AppColors.background,
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: AppTextStyles.bodySecondary),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _handleSend,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_isSubmitting) ...<Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              const Text('Send'),
            ],
          ),
        ),
      ],
    );
  }
}

class _AdminDepositDialog extends StatefulWidget {
  final Future<void> Function(
    String rawTargetAccountNumber,
    String rawAmount,
    String idempotencyKey,
  )
  onSubmit;

  const _AdminDepositDialog({required this.onSubmit});

  @override
  State<_AdminDepositDialog> createState() => _AdminDepositDialogState();
}

class _AdminDepositDialogState extends State<_AdminDepositDialog> {
  late final TextEditingController _accountNumberController;
  late final TextEditingController _amountController;
  late final String _idempotencyKey;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _accountNumberController = TextEditingController();
    _amountController = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _accountNumberController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
    });
    try {
      await widget.onSubmit(
        _accountNumberController.text,
        _amountController.text,
        _idempotencyKey,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Admin Deposit', style: AppTextStyles.sectionTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: _accountNumberController,
              enabled: !_isSubmitting,
              style: AppTextStyles.body,
              decoration: const InputDecoration(
                hintText: 'Target Account Number (NB-...)',
                fillColor: AppColors.background,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountController,
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: AppTextStyles.body,
              decoration: const InputDecoration(
                hintText: 'Amount (USD)',
                fillColor: AppColors.background,
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: Text('Cancel', style: AppTextStyles.bodySecondary),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _handleSubmit,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_isSubmitting) ...<Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              const Text('Deposit'),
            ],
          ),
        ),
      ],
    );
  }
}
