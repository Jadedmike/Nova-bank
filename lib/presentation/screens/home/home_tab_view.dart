import 'package:material_ui/material_ui.dart';

import '../../../app/backend_mode.dart';
import '../../../core/domain/entities/bank_account.dart';
import '../../../core/domain/entities/bank_transaction.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../layout/breakpoints.dart';
import '../../layout/responsive_content.dart';
import '../../widgets/action_tile_button.dart';
import '../../widgets/balance_hero_card.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/transaction_list_tile.dart';

/// Dedicated Home tab displaying the balance hero card, financial quick
/// actions, and a 5-item recent transactions preview across compact, medium,
/// expanded, and large viewports.
class HomeTabView extends StatelessWidget {
  static const int recentTransactionLimit = 5;

  final BackendMode backendMode;
  final BankAccount? account;
  final bool isAccountLoading;
  final bool hasNoAccount;
  final bool isProvisioning;
  final String? accountErrorMessage;
  final List<BankTransaction> transactions;
  final bool isTransactionsLoading;
  final String? transactionsErrorMessage;
  final bool isAdmin;
  final bool isRefreshing;
  final bool showHeaderLogout;
  final ScreenSizeClass sizeClass;
  final RefreshCallback onRefresh;
  final VoidCallback? onDesktopRefresh;
  final VoidCallback onLogout;
  final VoidCallback? onRetryAccount;
  final VoidCallback? onProvisionAccount;
  final VoidCallback? onCopyAccountNumber;
  final VoidCallback? onRetryTransactions;
  final VoidCallback onDeposit;
  final VoidCallback onAdminDeposit;
  final VoidCallback onWithdraw;
  final VoidCallback onTransfer;
  final VoidCallback onSeeAll;

  const HomeTabView({
    super.key,
    required this.backendMode,
    required this.account,
    required this.isAccountLoading,
    required this.hasNoAccount,
    required this.isProvisioning,
    required this.accountErrorMessage,
    required this.transactions,
    required this.isTransactionsLoading,
    required this.transactionsErrorMessage,
    required this.isAdmin,
    required this.isRefreshing,
    required this.showHeaderLogout,
    required this.sizeClass,
    required this.onRefresh,
    required this.onDesktopRefresh,
    required this.onLogout,
    required this.onRetryAccount,
    required this.onProvisionAccount,
    required this.onCopyAccountNumber,
    required this.onRetryTransactions,
    required this.onDeposit,
    required this.onAdminDeposit,
    required this.onWithdraw,
    required this.onTransfer,
    required this.onSeeAll,
  });

  String _localizedAccountStatus(
    AppLocalizations l10n,
    BankAccountStatus status,
  ) {
    return switch (status) {
      BankAccountStatus.active => l10n.accountStatusActive.toLowerCase(),
      BankAccountStatus.frozen => l10n.accountStatusFrozen.toLowerCase(),
      BankAccountStatus.closed => l10n.accountStatusClosed.toLowerCase(),
    };
  }

  Widget _buildHeader(AppLocalizations l10n) {
    return DashboardTabHeader(
      title: 'Nova Bank',
      subtitle: l10n.welcomeBack,
      onLogout: onLogout,
      onRefresh: sizeClass.showsDesktopRefreshButton ? onDesktopRefresh : null,
      isRefreshing: isRefreshing,
      isRefreshDisabled: isAccountLoading || isTransactionsLoading,
      showLogout: showHeaderLogout,
    );
  }

  Widget _buildTransactionsStateWidget(AppLocalizations l10n) {
    if (isAccountLoading || isTransactionsLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (transactionsErrorMessage != null && transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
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
                transactionsErrorMessage!,
                style: AppTextStyles.bodySecondary.copyWith(
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              if (onRetryTransactions != null) ...<Widget>[
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: onRetryTransactions,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.retry),
                ),
              ],
            ],
          ),
        ),
      );
    }

    if (transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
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
                l10n.noTransactionsYet,
                style: AppTextStyles.bodySecondary,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    final previewCount = transactions.length > recentTransactionLimit
        ? recentTransactionLimit
        : transactions.length;

    return Column(
      children: List<Widget>.generate(previewCount, (index) {
        return TransactionListTile(transaction: transactions[index]);
      }),
    );
  }

  Widget _buildTransactionsSliver({
    required AppLocalizations l10n,
    required double horizontalPadding,
  }) {
    if (isAccountLoading ||
        isTransactionsLoading ||
        (transactionsErrorMessage != null && transactions.isEmpty) ||
        transactions.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
          child: Center(child: _buildTransactionsStateWidget(l10n)),
        ),
      );
    }

    final previewCount = transactions.length > recentTransactionLimit
        ? recentTransactionLimit
        : transactions.length;

    return SliverPadding(
      padding: EdgeInsets.fromLTRB(horizontalPadding, 0, horizontalPadding, 24),
      sliver: SliverList.builder(
        itemCount: previewCount,
        itemBuilder: (context, index) {
          return TransactionListTile(transaction: transactions[index]);
        },
      ),
    );
  }

  Widget _buildRecentTransactionsHeader(AppLocalizations l10n) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: <Widget>[
        Expanded(
          child: Text(
            l10n.recentTransactions,
            style: AppTextStyles.sectionTitle,
          ),
        ),
        if (transactions.isNotEmpty)
          TextButton(onPressed: onSeeAll, child: Text(l10n.seeAll)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currentAccount = account;
    final isRemoteMode = backendMode == BackendMode.remote;
    final isInactiveAccount =
        currentAccount != null &&
        currentAccount.status != BankAccountStatus.active;
    final customerActionsDisabled = isRemoteMode
        ? (currentAccount == null || isInactiveAccount)
        : isInactiveAccount;
    final customerDisabledTooltip = currentAccount == null
        ? l10n.accountUnavailable
        : l10n.accountStatusTooltip(
            _localizedAccountStatus(l10n, currentAccount.status),
          );

    final bool depositDisabled = isRemoteMode ? !isAdmin : isInactiveAccount;
    final String? depositTooltip = isRemoteMode
        ? (isAdmin ? l10n.adminDeposit : l10n.adminOnlyInRemoteMode)
        : (isInactiveAccount ? customerDisabledTooltip : null);

    final balanceCard = BalanceHeroCard(
      account: currentAccount,
      isLoading: isAccountLoading,
      hasNoAccount: hasNoAccount,
      isProvisioning: isProvisioning,
      errorMessage: accountErrorMessage,
      onRetry: onRetryAccount,
      onProvisionAccount: onProvisionAccount,
      onCopyAccountNumber: onCopyAccountNumber,
    );

    final actionTilesRow = ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: (ResponsiveBreakpoints.actionTileMaxWidth * 3) + 24,
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: ActionTileButton(
              title: l10n.deposit,
              icon: Icons.arrow_downward_rounded,
              tooltip: depositTooltip,
              onTap: depositDisabled
                  ? null
                  : (isRemoteMode ? onAdminDeposit : onDeposit),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ActionTileButton(
              title: l10n.withdraw,
              icon: Icons.arrow_upward_rounded,
              tooltip: customerActionsDisabled ? customerDisabledTooltip : null,
              onTap: customerActionsDisabled ? null : onWithdraw,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ActionTileButton(
              title: l10n.transfer,
              icon: Icons.swap_horiz_rounded,
              tooltip: customerActionsDisabled ? customerDisabledTooltip : null,
              onTap: customerActionsDisabled ? null : onTransfer,
            ),
          ),
        ],
      ),
    );

    final Widget? remoteNotice = isRemoteMode && !isAdmin
        ? Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              l10n.remoteDepositsAdminOnlyNotice,
              style: AppTextStyles.caption,
            ),
          )
        : null;

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = ResponsiveContentLayout.horizontalPadding(
            availableWidth: constraints.maxWidth,
            sizeClass: sizeClass,
          );
          final innerWidth = ResponsiveContentLayout.innerContentWidth(
            availableWidth: constraints.maxWidth,
            sizeClass: sizeClass,
          );
          final useTwoColumn =
              (sizeClass.isExpanded || sizeClass.isLarge) &&
              innerWidth >= ResponsiveBreakpoints.homeTwoColumnMinContentWidth;

          final List<Widget> slivers;
          if (useTwoColumn) {
            final mainColumnWidth = (innerWidth * 0.42).clamp(320.0, 420.0);
            slivers = <Widget>[
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  0,
                  horizontalPadding,
                  24,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SizedBox(height: 16),
                      _buildHeader(l10n),
                      const SizedBox(height: 24),
                      Row(
                        key: const ValueKey<String>('homeTwoColumnLayout'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          SizedBox(
                            width: mainColumnWidth,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                balanceCard,
                                const SizedBox(height: 20),
                                actionTilesRow,
                                ?remoteNotice,
                              ],
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                _buildRecentTransactionsHeader(l10n),
                                const SizedBox(height: 16),
                                _buildTransactionsStateWidget(l10n),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ];
          } else {
            slivers = <Widget>[
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SizedBox(height: 16),
                      _buildHeader(l10n),
                      const SizedBox(height: 24),
                      balanceCard,
                      const SizedBox(height: 24),
                      Center(child: actionTilesRow),
                      ?remoteNotice,
                      const SizedBox(height: 28),
                      _buildRecentTransactionsHeader(l10n),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
              _buildTransactionsSliver(
                l10n: l10n,
                horizontalPadding: horizontalPadding,
              ),
            ];
          }

          return RefreshIndicator(
            onRefresh: onRefresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: slivers,
            ),
          );
        },
      ),
    );
  }
}
