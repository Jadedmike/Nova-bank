import 'package:material_ui/material_ui.dart';

import '../../core/domain/entities/bank_account.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import 'glass_container.dart';

/// Displays the authenticated user's primary [BankAccount] balance and
/// identifier in a Navy & Cyan hero card.
class BalanceHeroCard extends StatelessWidget {
  /// Loaded account to display, or `null` when loading or unavailable.
  final BankAccount? account;

  /// Whether account data is currently being fetched.
  final bool isLoading;

  /// Optional error message shown when [account] is unavailable.
  final String? errorMessage;

  const BalanceHeroCard({
    super.key,
    this.account,
    this.isLoading = false,
    this.errorMessage,
  });

  @override
  Widget build(BuildContext context) {
    final loadedAccount = account;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return GlassContainer(
      useBlur: true,
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      borderRadius: BorderRadius.circular(24),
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
            children: <Widget>[
              Expanded(
                child: Text(
                  'Current Balance',
                  style: AppTextStyles.bodySecondary,
                ),
              ),
              if (!isLoading && loadedAccount != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    loadedAccount.balance.currencyCode,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.onSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (isLoading)
            Text('Loading...', style: AppTextStyles.balance)
          else if (loadedAccount != null) ...<Widget>[
            Text(
              loadedAccount.balance.toString(),
              style: AppTextStyles.balance,
              softWrap: true,
            ),
            const SizedBox(height: 16),
            const Divider(color: AppColors.divider),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                const Icon(
                  Icons.account_balance_outlined,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Account ID: ${loadedAccount.id}',
                    style: AppTextStyles.accountId,
                    softWrap: true,
                  ),
                ),
              ],
            ),
          ] else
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
                    softWrap: true,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
