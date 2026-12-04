import 'package:material_ui/material_ui.dart';

import '../../../core/domain/entities/bank_transaction.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../layout/breakpoints.dart';
import '../../layout/responsive_content.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/transaction_list_tile.dart';

/// Dedicated Activity tab displaying the account's transaction history in the
/// exact order provided, along with loading, empty, error, and pagination
/// states.
class ActivityTabView extends StatelessWidget {
  final List<BankTransaction> transactions;
  final bool isLoading;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final RefreshCallback? onRefresh;
  final VoidCallback? onDesktopRefresh;
  final bool isRefreshing;
  final bool showHeaderLogout;
  final bool hasMore;
  final bool isLoadingMore;
  final String? paginationErrorMessage;
  final VoidCallback? onLoadMore;
  final VoidCallback onLogout;

  const ActivityTabView({
    super.key,
    required this.transactions,
    required this.isLoading,
    this.errorMessage,
    this.onRetry,
    this.onRefresh,
    this.onDesktopRefresh,
    this.isRefreshing = false,
    this.showHeaderLogout = true,
    this.hasMore = false,
    this.isLoadingMore = false,
    this.paginationErrorMessage,
    this.onLoadMore,
    required this.onLogout,
  });

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (!hasMore ||
        isLoadingMore ||
        paginationErrorMessage != null ||
        onLoadMore == null) {
      return false;
    }
    if (notification.metrics.pixels >=
        notification.metrics.maxScrollExtent - 120) {
      onLoadMore!();
    }
    return false;
  }

  Widget _buildPaginationFooter(
    AppLocalizations l10n,
    AppGlassTheme glassTheme,
    double horizontalPadding,
  ) {
    if (isLoadingMore) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          24,
        ),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }

    if (paginationErrorMessage != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          4,
          horizontalPadding,
          24,
        ),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: glassTheme.glassBorder),
          ),
          child: Row(
            children: <Widget>[
              const Icon(
                Icons.error_outline,
                size: 18,
                color: AppColors.danger,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  paginationErrorMessage!,
                  style: AppTextStyles.bodySecondary.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (onLoadMore != null)
                TextButton(onPressed: onLoadMore, child: Text(l10n.retry)),
            ],
          ),
        ),
      );
    }

    if (hasMore && onLoadMore != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          0,
          horizontalPadding,
          24,
        ),
        child: Center(
          child: TextButton(onPressed: onLoadMore, child: Text(l10n.loadMore)),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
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
            maxWidth: ResponsiveBreakpoints.activityMaxContentWidth,
          );

          final Widget scrollView = CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: <Widget>[
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const SizedBox(height: 16),
                      DashboardTabHeader(
                        title: l10n.navActivity,
                        subtitle: l10n.transactionHistorySubtitle,
                        onLogout: onLogout,
                        onRefresh: headerRefreshCallback,
                        isRefreshing: isRefreshing,
                        isRefreshDisabled: isLoading,
                        showLogout: showHeaderLogout,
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
              else if (errorMessage != null && transactions.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                        vertical: 24,
                      ),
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
                            errorMessage!,
                            style: AppTextStyles.bodySecondary.copyWith(
                              color: AppColors.textPrimary,
                            ),
                            textAlign: TextAlign.center,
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
                      ),
                    ),
                  ),
                )
              else if (transactions.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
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
                            l10n.noTransactionsYet,
                            style: AppTextStyles.bodySecondary,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else ...<Widget>[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    0,
                    horizontalPadding,
                    (hasMore || isLoadingMore || paginationErrorMessage != null)
                        ? 8
                        : 24,
                  ),
                  sliver: SliverList.builder(
                    itemCount: transactions.length,
                    itemBuilder: (context, index) {
                      return TransactionListTile(
                        transaction: transactions[index],
                      );
                    },
                  ),
                ),
                if (hasMore || isLoadingMore || paginationErrorMessage != null)
                  SliverToBoxAdapter(
                    child: _buildPaginationFooter(
                      l10n,
                      glassTheme,
                      horizontalPadding,
                    ),
                  ),
              ],
            ],
          );

          return NotificationListener<ScrollNotification>(
            onNotification: _handleScrollNotification,
            child: onRefresh != null
                ? RefreshIndicator(onRefresh: onRefresh!, child: scrollView)
                : scrollView,
          );
        },
      ),
    );
  }
}
