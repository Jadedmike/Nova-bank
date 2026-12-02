import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';

/// Responsive, accessible action tile for primary banking operations such as
/// Deposit, Withdraw, and Transfer.
class ActionTileButton extends StatelessWidget {
  /// Visible action label.
  final String title;

  /// Leading action icon.
  final IconData icon;

  /// Callback invoked when tapped; when `null`, the tile renders disabled.
  final VoidCallback? onTap;

  /// Optional accessibility/hover tooltip; defaults to [title].
  final String? tooltip;

  const ActionTileButton({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final isEnabled = onTap != null;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Semantics(
      button: true,
      enabled: isEnabled,
      label: title,
      child: Tooltip(
        message: tooltip ?? title,
        excludeFromSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: ExcludeSemantics(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Ink(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    gradient: isEnabled
                        ? LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: <Color>[
                              glassTheme.glassSurfaceStart,
                              glassTheme.glassSurfaceEnd,
                            ],
                          )
                        : null,
                    color: isEnabled ? null : AppColors.surfaceSecondary,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isEnabled
                          ? glassTheme.glassBorder
                          : AppColors.divider,
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: const BoxDecoration(
                          color: AppColors.background,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          icon,
                          size: 20,
                          color: isEnabled
                              ? AppColors.primary
                              : AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        title,
                        style: AppTextStyles.bodySecondary.copyWith(
                          color: isEnabled
                              ? AppColors.textPrimary
                              : AppColors.textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                        softWrap: true,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
