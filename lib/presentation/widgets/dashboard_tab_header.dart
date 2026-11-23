import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import 'glass_container.dart';

/// Reusable header bar for Dashboard tab views with brand icon, title,
/// subtitle, and logout action.
class DashboardTabHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback onLogout;

  const DashboardTabHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onLogout,
  });

  @override
  Widget build(BuildContext context) {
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
            onPressed: onLogout,
          ),
        ),
      ],
    );
  }
}
