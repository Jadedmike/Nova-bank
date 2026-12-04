import 'package:material_ui/material_ui.dart';

import '../../core/domain/entities/bank_account.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';
import 'glass_container.dart';
import 'nova_card_artwork.dart';

/// Displays the authenticated user's primary [BankAccount] balance and
/// identifier in a Navy & Cyan hero card.
class BalanceHeroCard extends StatelessWidget {
  /// Loaded account to display, or `null` when loading, empty, or unavailable.
  final BankAccount? account;

  /// Whether account data is currently being fetched.
  final bool isLoading;

  /// Whether the authenticated user has no provisioned account yet.
  final bool hasNoAccount;

  /// Whether primary account provisioning is currently in flight.
  final bool isProvisioning;

  /// Optional error message shown when [account] failed to load.
  final String? errorMessage;

  /// Optional callback to retry loading the account after a failure.
  final VoidCallback? onRetry;

  /// Optional callback to explicitly provision a primary account when absent.
  final VoidCallback? onProvisionAccount;

  /// Optional callback invoked when the user taps the copy account number button.
  final VoidCallback? onCopyAccountNumber;

  const BalanceHeroCard({
    super.key,
    this.account,
    this.isLoading = false,
    this.hasNoAccount = false,
    this.isProvisioning = false,
    this.errorMessage,
    this.onRetry,
    this.onProvisionAccount,
    this.onCopyAccountNumber,
  });

  String _formatStatus(AppLocalizations l10n, BankAccountStatus status) {
    return switch (status) {
      BankAccountStatus.active => l10n.accountStatusActive,
      BankAccountStatus.frozen => l10n.accountStatusFrozen,
      BankAccountStatus.closed => l10n.accountStatusClosed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final loadedAccount = account;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return GlassContainer(
      useBlur: true,
      width: double.infinity,
      padding: EdgeInsets.zero,
      borderRadius: BorderRadius.circular(24),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          AppColors.cardTealStart,
          AppColors.cardTealMid,
          AppColors.cardTealEnd,
        ],
      ),
      borderColor: glassTheme.glassHighlightBorder,
      boxShadow: const <BoxShadow>[
        BoxShadow(
          color: AppColors.glassShadow,
          blurRadius: 24,
          offset: Offset(0, 12),
        ),
      ],
      child: ClipRRect(
        borderRadius: BorderRadius.circular(23),
        child: Stack(
          children: <Widget>[
            const Positioned.fill(
              child: ExcludeSemantics(
                child: IgnorePointer(
                  child: CustomPaint(
                    painter: NovaCardPatternPainter(
                      primaryLineColor: Color(0x38F4F8FB),
                      secondaryGlowColor: Color(0x22B9F52A),
                      seedOffset: 0.3,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppColors.neonLime,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                l10n.currentBalance,
                                style: AppTextStyles.bodySecondary.copyWith(
                                  color: AppColors.iceWhite.withValues(
                                    alpha: 0.88,
                                  ),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (!isLoading && loadedAccount != null) ...<Widget>[
                        if (loadedAccount.status !=
                            BankAccountStatus.active) ...<Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.navy.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.danger),
                            ),
                            child: Text(
                              _formatStatus(l10n, loadedAccount.status),
                              style: AppTextStyles.caption.copyWith(
                                color: AppColors.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.navy.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: AppColors.iceWhite.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Text(
                            loadedAccount.balance.currencyCode,
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.iceWhite,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (isLoading)
                    Text(l10n.loading, style: AppTextStyles.balance)
                  else if (loadedAccount != null) ...<Widget>[
                    Text(
                      loadedAccount.balance.toString(),
                      textDirection: TextDirection.ltr,
                      style: AppTextStyles.balance.copyWith(
                        color: AppColors.iceWhite,
                      ),
                      softWrap: true,
                    ),
                    const SizedBox(height: 18),
                    Divider(
                      color: AppColors.iceWhite.withValues(alpha: 0.2),
                      height: 1,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: <Widget>[
                        const Icon(
                          Icons.account_balance_outlined,
                          size: 16,
                          color: AppColors.neonLime,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.accountIdLabel(loadedAccount.accountNumber),
                            style: AppTextStyles.accountId.copyWith(
                              color: AppColors.iceWhite.withValues(alpha: 0.92),
                            ),
                            softWrap: true,
                          ),
                        ),
                        if (loadedAccount.accountNumber.trim().isNotEmpty &&
                            onCopyAccountNumber != null) ...<Widget>[
                          const SizedBox(width: 4),
                          IconButton(
                            onPressed: onCopyAccountNumber,
                            tooltip: l10n.copyAccountNumber,
                            icon: const Icon(
                              Icons.copy_rounded,
                              size: 18,
                              color: AppColors.neonLime,
                            ),
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 44,
                            ),
                            padding: EdgeInsets.zero,
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                  ] else if (hasNoAccount) ...<Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 20,
                          color: AppColors.neonLime,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            l10n.noBankAccountYet,
                            style: AppTextStyles.bodySecondary.copyWith(
                              color: AppColors.iceWhite,
                            ),
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                    if (onProvisionAccount != null) ...<Widget>[
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: isProvisioning ? null : onProvisionAccount,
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
                  ] else ...<Widget>[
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
                            style: AppTextStyles.bodySecondary.copyWith(
                              color: AppColors.iceWhite,
                            ),
                            softWrap: true,
                          ),
                        ),
                      ],
                    ),
                    if (onRetry != null) ...<Widget>[
                      const SizedBox(height: 12),
                      TextButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(l10n.retry),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
