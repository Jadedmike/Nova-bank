import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router/app_routes.dart';
import '../../../app/router/auth_navigation_notifier.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/primary_button.dart';

/// Fallback screen rendered when navigating to an unknown or invalid route.
class RouteNotFoundScreen extends ConsumerWidget {
  final String location;

  const RouteNotFoundScreen({super.key, required this.location});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: GlassContainer(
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
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.explore_off_rounded,
                        color: AppColors.danger,
                        size: 36,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.pageNotFound,
                        style: AppTextStyles.screenTitle,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        location.isEmpty
                            ? l10n.routeNotFoundGeneric
                            : l10n.routeNotFoundForPath(location),
                        style: AppTextStyles.bodySecondary,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      PrimaryButton(
                        text: l10n.returnToNovaBank,
                        onPressed: () {
                          final status = ref.read(authNavigationProvider);
                          final targetName = switch (status) {
                            AuthNavigationStatus.authenticated =>
                              AppRoutes.dashboardName,
                            AuthNavigationStatus.unauthenticatedHasUsers =>
                              AppRoutes.loginName,
                            AuthNavigationStatus.unauthenticatedNoUsers =>
                              AppRoutes.registerName,
                            AuthNavigationStatus.unknown =>
                              AppRoutes.splashName,
                          };
                          context.goNamed(targetName);
                        },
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
