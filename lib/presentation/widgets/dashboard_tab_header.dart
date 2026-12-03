import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';
import 'glass_container.dart';

/// Reusable header bar for Dashboard tab views with brand icon, title,
/// subtitle, optional desktop refresh action, and optional logout action.
class DashboardTabHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onLogout;
  final VoidCallback? onRefresh;
  final bool isRefreshing;
  final bool isRefreshDisabled;
  final bool showLogout;

  const DashboardTabHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onLogout,
    this.onRefresh,
    this.isRefreshing = false,
    this.isRefreshDisabled = false,
    this.showLogout = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        GlassContainer(
          padding: const EdgeInsets.all(10),
          borderRadius: BorderRadius.circular(14),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[AppColors.cardTealStart, AppColors.cardTealMid],
          ),
          borderColor: glassTheme.glassHighlightBorder,
          child: const Icon(
            Icons.account_balance_rounded,
            color: AppColors.neonLime,
            size: 22,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  title,
                  style: AppTextStyles.appTitle,
                  maxLines: 1,
                  softWrap: false,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: AppTextStyles.bodySecondary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        if (onRefresh != null) ...<Widget>[
          const SizedBox(width: 12),
          GlassContainer(
            borderRadius: BorderRadius.circular(14),
            borderColor: glassTheme.glassHighlightBorder,
            child: IconButton(
              key: const ValueKey<String>('desktopRefreshButton'),
              icon: isRefreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primary,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded),
              color: AppColors.textPrimary,
              tooltip: l10n.refresh,
              onPressed: (isRefreshing || isRefreshDisabled) ? null : onRefresh,
            ),
          ),
        ],
        if (showLogout) ...<Widget>[
          const SizedBox(width: 12),
          GlassContainer(
            borderRadius: BorderRadius.circular(14),
            borderColor: glassTheme.glassHighlightBorder,
            child: IconButton(
              icon: const Icon(Icons.logout),
              color: AppColors.textPrimary,
              tooltip: l10n.logout,
              onPressed: onLogout,
            ),
          ),
        ],
      ],
    );
  }
}
