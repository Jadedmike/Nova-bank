import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../presentation/screens/auth/auth_choice_screen.dart';
import '../../presentation/screens/auth/login_screen.dart';
import '../../presentation/screens/auth/register_screen.dart';
import '../../presentation/screens/home/dashboard_screen.dart';
import '../../presentation/screens/not_found/route_not_found_screen.dart';
import '../../presentation/screens/onboarding/get_started_screen.dart';
import '../../presentation/screens/splash/splash_screen.dart';
import '../providers/onboarding_provider.dart';
import 'app_routes.dart';
import 'auth_navigation_notifier.dart';

/// Resolves onboarding- and authentication-aware route redirects purely from
/// routing state.
///
/// Returning `null` allows navigation to proceed; otherwise returns the target
/// path. Every combination of [AuthNavigationStatus] and
/// [hasCompletedOnboarding] converges in at most one redirect hop to prevent
/// redirect loops.
String? resolveAppRedirect({
  required AuthNavigationStatus authStatus,
  required String location,
  required bool hasRouteError,
  bool hasCompletedOnboarding = true,
}) {
  if (hasRouteError) {
    return null;
  }

  switch (authStatus) {
    case AuthNavigationStatus.unknown:
      if (location == AppRoutes.splashPath) {
        return null;
      }
      return AppRoutes.splashPath;

    case AuthNavigationStatus.authenticated:
      if (location == AppRoutes.dashboardPath) {
        return null;
      }
      if (location == AppRoutes.rootPath ||
          location == AppRoutes.splashPath ||
          location == AppRoutes.getStartedPath ||
          location == AppRoutes.authChoicePath ||
          location == AppRoutes.loginPath ||
          location == AppRoutes.registerPath) {
        return AppRoutes.dashboardPath;
      }
      return null;

    case AuthNavigationStatus.unauthenticatedHasUsers:
      if (!hasCompletedOnboarding) {
        return location == AppRoutes.getStartedPath
            ? null
            : AppRoutes.getStartedPath;
      }
      if (location == AppRoutes.getStartedPath) {
        return AppRoutes.authChoicePath;
      }
      if (location == AppRoutes.authChoicePath ||
          location == AppRoutes.loginPath ||
          location == AppRoutes.registerPath) {
        return null;
      }
      return AppRoutes.loginPath;

    case AuthNavigationStatus.unauthenticatedNoUsers:
      if (!hasCompletedOnboarding) {
        return location == AppRoutes.getStartedPath
            ? null
            : AppRoutes.getStartedPath;
      }
      if (location == AppRoutes.getStartedPath) {
        return AppRoutes.authChoicePath;
      }
      if (location == AppRoutes.authChoicePath ||
          location == AppRoutes.registerPath ||
          location == AppRoutes.loginPath) {
        return null;
      }
      return AppRoutes.registerPath;
  }
}

Page<void> _buildSubtleFadePage({
  required BuildContext context,
  required GoRouterState state,
  required Widget child,
}) {
  final disableAnimations = MediaQuery.disableAnimationsOf(context);
  return CustomTransitionPage<void>(
    key: state.pageKey,
    name: state.name,
    child: child,
    transitionDuration: disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 220),
    reverseTransitionDuration: disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 180),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (disableAnimations) return child;
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      );
    },
  );
}

/// Initial location used when constructing [appRouterProvider].
///
/// Overridable in tests that exercise a specific entry route directly.
@visibleForTesting
final appRouterInitialLocationProvider = Provider<String>((ref) {
  return AppRoutes.splashPath;
});

/// Optional [NavigatorObserver] list attached to [appRouterProvider].
@visibleForTesting
final appRouterObserversProvider = Provider<List<NavigatorObserver>>((ref) {
  return const <NavigatorObserver>[];
});

class _RouterRefreshListenable extends ChangeNotifier {
  void notify() {
    notifyListeners();
  }
}

/// Centralized [GoRouter] instance synchronized with [authNavigationProvider]
/// and [onboardingProvider].
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshListenable = _RouterRefreshListenable();

  ref.listen<AuthNavigationStatus>(authNavigationProvider, (previous, next) {
    if (previous != next) {
      refreshListenable.notify();
    }
  });

  ref.listen<bool>(onboardingProvider, (previous, next) {
    if (previous != next) {
      refreshListenable.notify();
    }
  });

  final router = GoRouter(
    initialLocation: ref.watch(appRouterInitialLocationProvider),
    observers: ref.watch(appRouterObserversProvider),
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      return resolveAppRedirect(
        authStatus: ref.read(authNavigationProvider),
        location: state.matchedLocation,
        hasRouteError: state.error != null,
        hasCompletedOnboarding: ref.read(onboardingProvider),
      );
    },
    routes: <RouteBase>[
      // GoRouter requires a matched root route so '/' does not emit an error
      // state prior to top-level resolveAppRedirect evaluation.
      GoRoute(
        path: AppRoutes.rootPath,
        redirect: (context, state) => AppRoutes.splashPath,
      ),
      GoRoute(
        path: AppRoutes.splashPath,
        name: AppRoutes.splashName,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.getStartedPath,
        name: AppRoutes.getStartedName,
        pageBuilder: (context, state) => _buildSubtleFadePage(
          context: context,
          state: state,
          child: const GetStartedScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.authChoicePath,
        name: AppRoutes.authChoiceName,
        pageBuilder: (context, state) => _buildSubtleFadePage(
          context: context,
          state: state,
          child: const AuthChoiceScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.loginPath,
        name: AppRoutes.loginName,
        pageBuilder: (context, state) => _buildSubtleFadePage(
          context: context,
          state: state,
          child: const LoginScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.registerPath,
        name: AppRoutes.registerName,
        pageBuilder: (context, state) => _buildSubtleFadePage(
          context: context,
          state: state,
          child: const RegisterScreen(),
        ),
      ),
      GoRoute(
        path: AppRoutes.dashboardPath,
        name: AppRoutes.dashboardName,
        builder: (context, state) => const DashboardScreen(),
      ),
    ],
    errorBuilder: (context, state) =>
        RouteNotFoundScreen(location: state.uri.toString()),
  );

  ref.onDispose(() {
    router.dispose();
    refreshListenable.dispose();
  });

  return router;
});
