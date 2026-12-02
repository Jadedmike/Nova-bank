import 'package:material_ui/material_ui.dart';

import '../../../core/domain/entities/bank_account.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../layout/breakpoints.dart';
import '../../layout/responsive_content.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/locale_selector_chips.dart';

/// Dedicated Account tab displaying real [BankAccount] details, loading state,
/// empty account state, error state, and optional language selection.
class AccountTabView extends StatelessWidget {
  final BankAccount? account;
  final bool isLoading;
  final bool hasNoAccount;
  final bool isProvisioning;
  final String? errorMessage;
  final VoidCallback onLogout;
  final VoidCallback? onRetry;
  final RefreshCallback? onRefresh;
  final VoidCallback? onDesktopRefresh;
  final bool isRefreshing;
  final bool showHeaderLogout;
  final VoidCallback? onProvisionAccount;
  final VoidCallback? onCopyAccountNumber;
  final Locale? selectedLocale;
  final ValueChanged<Locale>? onLocaleChanged;

  const AccountTabView({
    super.key,
    required this.account,
    required this.isLoading,
    this.hasNoAccount = false,
    this.isProvisioning = false,
    required this.errorMessage,
    required this.onLogout,
    this.onRetry,
    this.onRefresh,
    this.onDesktopRefresh,
    this.isRefreshing = false,
    this.showHeaderLogout = true,
    this.onProvisionAccount,
    this.onCopyAccountNumber,
    this.selectedLocale,
    this.onLocaleChanged,
  });

  String _formatStatus(AppLocalizations l10n, BankAccountStatus status) {
    return switch (status) {
      BankAccountStatus.active => l10n.accountStatusActive,
      BankAccountStatus.frozen => l10n.accountStatusFrozen,
      BankAccountStatus.closed => l10n.accountStatusClosed,
    };
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    TextDirection? valueTextDirection,
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: trailing != null
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            flex: 2,
            child: Text(label, style: AppTextStyles.bodySecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textDirection: valueTextDirection,
              style: AppTextStyles.cardTitle,
              textAlign: TextAlign.end,
            ),
          ),
          if (trailing != null) ...<Widget>[const SizedBox(width: 4), trailing],
        ],
      ),
    );
  }

  Widget _buildLanguageCard(AppLocalizations l10n, AppGlassTheme glassTheme) {
    final currentLocale = selectedLocale!;
    final onChanged = onLocaleChanged!;

    return GlassContainer(
      useBlur: false,
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      borderRadius: BorderRadius.circular(20),
      borderColor: glassTheme.glassHighlightBorder,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(l10n.language, style: AppTextStyles.sectionTitle),
          const SizedBox(height: 12),
          LocaleSelectorChips(
            selectedLocale: currentLocale,
            onLocaleChanged: onChanged,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final currentAccount = account;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;
    final sizeClass = ResponsiveBreakpoints.of(context);
    final VoidCallback? headerRefreshCallback =
        sizeClass.showsDesktopRefreshButton
        ? (onDesktopRefresh ?? (onRefresh != null ? () => onRefresh!() : null))
        : null;

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = ResponsiveContentLayout.horizontalPadding(
            availableWidth: constraints.maxWidth,
            sizeClass: sizeClass,
            maxWidth: ResponsiveBreakpoints.accountMaxContentWidth,
          );

          final Widget scrollView = CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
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
                      DashboardTabHeader(
                        title: l10n.navAccount,
                        subtitle: l10n.accountOverviewSubtitle,
                        onLogout: onLogout,
                        onRefresh: headerRefreshCallback,
                        isRefreshing: isRefreshing,
                        isRefreshDisabled: isLoading,
                        showLogout: showHeaderLogout,
                      ),
                      const SizedBox(height: 24),
                      if (isLoading)
                        const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: CircularProgressIndicator(),
                          ),
                        )
                      else if (currentAccount == null && hasNoAccount)
                        GlassContainer(
                          useBlur: true,
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          borderRadius: BorderRadius.circular(20),
                          borderColor: glassTheme.glassHighlightBorder,
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: AppColors.glassShadow,
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Icon(
                                    Icons.account_balance_wallet_outlined,
                                    size: 20,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      l10n.noBankAccountYet,
                                      style: AppTextStyles.bodySecondary
                                          .copyWith(
                                            color: AppColors.textPrimary,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              if (onProvisionAccount != null) ...<Widget>[
                                const SizedBox(height: 16),
                                ElevatedButton(
                                  onPressed: isProvisioning
                                      ? null
                                      : onProvisionAccount,
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 10,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      if (isProvisioning) ...<Widget>[
                                        const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                      ],
                                      Text(l10n.createPrimaryAccount),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else if (currentAccount == null)
                        GlassContainer(
                          useBlur: true,
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          borderRadius: BorderRadius.circular(20),
                          borderColor: glassTheme.glassHighlightBorder,
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: AppColors.glassShadow,
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  const Icon(
                                    Icons.error_outline,
                                    size: 20,
                                    color: AppColors.danger,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      errorMessage ?? l10n.accountUnavailable,
                                      style: AppTextStyles.bodySecondary
                                          .copyWith(
                                            color: AppColors.textPrimary,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                              if (onRetry != null) ...<Widget>[
                                const SizedBox(height: 12),
                                TextButton.icon(
                                  onPressed: onRetry,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 18,
                                  ),
                                  label: Text(l10n.retry),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        GlassContainer(
                          useBlur: true,
                          width: double.infinity,
                          padding: const EdgeInsets.all(20),
                          borderRadius: BorderRadius.circular(20),
                          borderColor: glassTheme.glassHighlightBorder,
                          boxShadow: const <BoxShadow>[
                            BoxShadow(
                              color: AppColors.glassShadow,
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(
                                l10n.accountDetails,
                                style: AppTextStyles.sectionTitle,
                              ),
                              const SizedBox(height: 8),
                              _buildDetailRow(
                                label: l10n.accountId,
                                value: currentAccount.accountNumber,
                                valueTextDirection: TextDirection.ltr,
                                trailing:
                                    currentAccount.accountNumber
                                            .trim()
                                            .isNotEmpty &&
                                        onCopyAccountNumber != null
                                    ? IconButton(
                                        onPressed: onCopyAccountNumber,
                                        tooltip: l10n.copyAccountNumber,
                                        icon: const Icon(
                                          Icons.copy_rounded,
                                          size: 18,
                                          color: AppColors.primary,
                                        ),
                                        constraints: const BoxConstraints(
                                          minWidth: 44,
                                          minHeight: 44,
                                        ),
                                        padding: EdgeInsets.zero,
                                        visualDensity: VisualDensity.compact,
                                      )
                                    : null,
                              ),
                              const Divider(color: AppColors.divider),
                              _buildDetailRow(
                                label: l10n.status,
                                value: _formatStatus(
                                  l10n,
                                  currentAccount.status,
                                ),
                              ),
                              const Divider(color: AppColors.divider),
                              _buildDetailRow(
                                label: l10n.ownerId,
                                value: currentAccount.ownerUserId,
                                valueTextDirection: TextDirection.ltr,
                              ),
                              const Divider(color: AppColors.divider),
                              _buildDetailRow(
                                label: l10n.currency,
                                value: currentAccount.balance.currencyCode,
                                valueTextDirection: TextDirection.ltr,
                              ),
                              const Divider(color: AppColors.divider),
                              _buildDetailRow(
                                label: l10n.currentBalance,
                                value: currentAccount.balance.toString(),
                                valueTextDirection: TextDirection.ltr,
                              ),
                            ],
                          ),
                        ),
                      if (selectedLocale != null &&
                          onLocaleChanged != null) ...<Widget>[
                        const SizedBox(height: 16),
                        _buildLanguageCard(l10n, glassTheme),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );

          return onRefresh != null
              ? RefreshIndicator(onRefresh: onRefresh!, child: scrollView)
              : scrollView;
        },
      ),
    );
  }
}
