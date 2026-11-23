import 'package:material_ui/material_ui.dart';

import '../../../core/domain/entities/bank_account.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/glass_container.dart';

/// Dedicated Account tab displaying real [BankAccount] details, loading state,
/// and error state.
class AccountTabView extends StatelessWidget {
  final BankAccount? account;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback onLogout;

  const AccountTabView({
    super.key,
    required this.account,
    required this.isLoading,
    required this.errorMessage,
    required this.onLogout,
  });

  Widget _buildDetailRow({required String label, required String value}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                      child: Row(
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
                            value: currentAccount.id,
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
