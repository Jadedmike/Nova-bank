import 'package:material_ui/material_ui.dart';

import '../../../core/domain/entities/bank_account.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/glass_container.dart';

/// Dedicated Account tab displaying real [BankAccount] details, loading state,
/// empty account state, and error state.
class AccountTabView extends StatelessWidget {
  final BankAccount? account;
  final bool isLoading;
  final bool hasNoAccount;
  final bool isProvisioning;
  final String? errorMessage;
  final VoidCallback onLogout;
  final VoidCallback? onRetry;
  final VoidCallback? onProvisionAccount;
  final VoidCallback? onCopyAccountNumber;

  const AccountTabView({
    super.key,
    required this.account,
    required this.isLoading,
    this.hasNoAccount = false,
    this.isProvisioning = false,
    required this.errorMessage,
    required this.onLogout,
    this.onRetry,
    this.onProvisionAccount,
    this.onCopyAccountNumber,
  });

  String _formatStatus(BankAccountStatus status) {
    return switch (status) {
      BankAccountStatus.active => 'Active',
      BankAccountStatus.frozen => 'Frozen',
      BankAccountStatus.closed => 'Closed',
    };
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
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
              style: AppTextStyles.cardTitle,
              textAlign: TextAlign.end,
            ),
          ),
          if (trailing != null) ...<Widget>[const SizedBox(width: 4), trailing],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentAccount = account;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: <Widget>[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SizedBox(height: 16),
                  DashboardTabHeader(
                    title: 'Account',
                    subtitle: 'Account overview',
                    onLogout: onLogout,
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
                                  'No bank account found yet.',
                                  style: AppTextStyles.bodySecondary.copyWith(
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
                                  const Text('Create Primary Account'),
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
                                  errorMessage ?? 'Account unavailable',
                                  style: AppTextStyles.bodySecondary.copyWith(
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
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text('Retry'),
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
                            'Account Details',
                            style: AppTextStyles.sectionTitle,
                          ),
                          const SizedBox(height: 8),
                          _buildDetailRow(
                            label: 'Account ID',
                            value: currentAccount.accountNumber,
                            trailing:
                                currentAccount.accountNumber
                                        .trim()
                                        .isNotEmpty &&
                                    onCopyAccountNumber != null
                                ? IconButton(
                                    onPressed: onCopyAccountNumber,
                                    tooltip: 'Copy account number',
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
                            label: 'Status',
                            value: _formatStatus(currentAccount.status),
                          ),
                          const Divider(color: AppColors.divider),
                          _buildDetailRow(
                            label: 'Owner ID',
                            value: currentAccount.ownerUserId,
                          ),
                          const Divider(color: AppColors.divider),
                          _buildDetailRow(
                            label: 'Currency',
                            value: currentAccount.balance.currencyCode,
                          ),
                          const Divider(color: AppColors.divider),
                          _buildDetailRow(
                            label: 'Current Balance',
                            value: currentAccount.balance.toString(),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
