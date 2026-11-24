import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/banking_providers.dart';
import '../../../core/domain/entities/bank_account.dart';
import '../../../core/domain/entities/bank_transaction.dart';
import '../../../core/domain/entities/transfer_receipt.dart';
import '../../../core/domain/money.dart';
import '../../../core/errors/banking_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/idempotency_key_generator.dart';
import '../../utils/banking_failure_message_mapper.dart';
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
  BankAccount? _account;
  List<BankTransaction> _transactions = const <BankTransaction>[];
  bool _isLoading = true;
  String? _accountError;
  bool _isLoggingOut = false;
  bool _hasNavigatedToLogin = false;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  bool _handleSessionExpiration(BankingFailure failure) {
    if (!mounted || _hasNavigatedToLogin) return true;

    if (failure is UnauthenticatedFailure) {
      _hasNavigatedToLogin = true;
      _showMessage(_mapFailureMessage(failure));
      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const LoginScreen()));
      return true;
    }

    return false;
  }

  Future<void> _loadData() async {
    final accountResult = await ref
        .read(accountRepositoryProvider)
        .getCurrentAccount();

    if (!mounted) return;

    switch (accountResult) {
      case Failure<BankAccount?>(:final failure):
        if (_handleSessionExpiration(failure)) return;
        setState(() {
          _account = null;
          _transactions = const <BankTransaction>[];
          _isLoading = false;
          _accountError = _mapFailureMessage(failure);
        });
        return;
      case Success<BankAccount?>(value: final loadedAccount):
        if (loadedAccount == null) {
          setState(() {
            _account = null;
            _transactions = const <BankTransaction>[];
            _isLoading = false;
            _accountError = 'Account unavailable';
          });
          return;
        }

        final txResult = await ref
            .read(transactionRepositoryProvider)
            .getTransactions(accountId: loadedAccount.id);

        if (!mounted) return;

        switch (txResult) {
          case Success<List<BankTransaction>>(value: final loadedTransactions):
            setState(() {
              _account = loadedAccount;
              _transactions = loadedTransactions;
              _isLoading = false;
              _accountError = null;
            });
          case Failure<List<BankTransaction>>(:final failure):
            if (_handleSessionExpiration(failure)) return;
            setState(() {
              _account = loadedAccount;
              _transactions = const <BankTransaction>[];
              _isLoading = false;
              _accountError = null;
            });
            _showMessage(_mapFailureMessage(failure));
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
    final currentAccount = _account;
    if (currentAccount == null) {
      _showMessage(_accountError ?? 'Account unavailable');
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
                await _loadData();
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

  Future<void> _showTransferDialog() async {
    final currentAccount = _account;
    if (currentAccount == null) {
      _showMessage(_accountError ?? 'Account unavailable');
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
                await _loadData();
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

  Widget _buildTransactionsSliver() {
    if (_isLoading) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_transactions.isEmpty) {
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
        itemCount: _transactions.length,
        itemBuilder: (context, index) {
          return TransactionListTile(transaction: _transactions[index]);
        },
      ),
    );
  }

  Widget _buildHomeTab(BankAccount? currentAccount) {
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
                    isLoading: _isLoading,
                    errorMessage: _accountError,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: ActionTileButton(
                          title: 'Deposit',
                          icon: Icons.arrow_downward_rounded,
                          onTap: () {
                            _showAmountDialog(
                              title: 'Deposit',
                              isDeposit: true,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ActionTileButton(
                          title: 'Withdraw',
                          icon: Icons.arrow_upward_rounded,
                          onTap: () {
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
                          onTap: _showTransferDialog,
                        ),
                      ),
                    ],
                  ),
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
          _buildTransactionsSliver(),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentAccount = _account;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: IndexedStack(
          index: _selectedIndex,
          children: <Widget>[
            _buildHomeTab(currentAccount),
            ActivityTabView(
              transactions: _transactions,
              isLoading: _isLoading,
              onLogout: _logout,
            ),
            AccountTabView(
              account: currentAccount,
              isLoading: _isLoading,
              errorMessage: _accountError,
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
                hintText: 'Account ID',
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
