import 'package:material_ui/material_ui.dart';

import '../../../core/domain/entities/bank_transaction.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/transaction_list_tile.dart';

/// Dedicated Activity tab displaying the account's transaction history in the
/// exact order provided, along with loading and empty states.
class ActivityTabView extends StatelessWidget {
  final List<BankTransaction> transactions;
  final bool isLoading;
  final VoidCallback onLogout;

  const ActivityTabView({
    super.key,
    required this.transactions,
    required this.isLoading,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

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
                  DashboardTabHeader(
                    title: 'Activity',
                    subtitle: 'Transaction history',
                    onLogout: onLogout,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
          if (isLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(child: CircularProgressIndicator()),
            )
          else if (transactions.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              glassTheme.glassSurfaceStart,
                              glassTheme.glassSurfaceEnd,
                            ],
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(color: glassTheme.glassBorder),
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
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              sliver: SliverList.builder(
                itemCount: transactions.length,
                itemBuilder: (context, index) {
                  return TransactionListTile(transaction: transactions[index]);
                },
              ),
            ),
        ],
      ),
    );
  }
}
