import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/remote/datasources/supabase_auth_datasource.dart';
import '../backend_mode.dart';
import '../providers/banking_providers.dart';
import '../providers/card_providers.dart';
import '../providers/dashboard_providers.dart';

/// Authentication-derived navigation states used by the declarative router.
///
/// Session validation and authentication operations remain in [AuthRepository];
/// this enum only represents the navigation state resolved from those results.
enum AuthNavigationStatus {
  /// Session restoration has not yet completed or ended in a recoverable error.
  unknown,

  /// An active authenticated session exists.
  authenticated,

  /// No active session exists, and at least one registered user may exist.
  unauthenticatedHasUsers,

  /// No active session exists, and no registered user exists yet.
  unauthenticatedNoUsers,
}

/// Initial [AuthNavigationStatus] before session restoration completes.
///
/// Overridable in tests that mount a specific initial route directly.
@visibleForTesting
final initialAuthNavigationStatusProvider = Provider<AuthNavigationStatus>((
  ref,
) {
  return AuthNavigationStatus.unknown;
});

/// Stream of sanitized remote auth lifecycle events in [BackendMode.remote].
///
/// Returns `null` in [BackendMode.mock] so Mock Mode never reads
/// [supabaseAuthDataSourceProvider] or [supabaseClientProvider].
final remoteAuthSessionEventsProvider =
    Provider<Stream<RemoteAuthSessionEvent>?>((ref) {
      if (ref.watch(backendModeProvider) != BackendMode.remote) {
        return null;
      }
      return ref.watch(supabaseAuthDataSourceProvider).authStateChanges;
    });

/// Bridges authentication/session outcomes to the centralized router.
class AuthNavigationNotifier extends Notifier<AuthNavigationStatus> {
  @override
  AuthNavigationStatus build() {
    final initialStatus = ref.watch(initialAuthNavigationStatusProvider);
    final remoteEvents = ref.watch(remoteAuthSessionEventsProvider);

    if (remoteEvents != null) {
      final subscription = remoteEvents.listen(
        _handleRemoteAuthEvent,
        onError: (Object _, StackTrace _) {},
      );
      ref.onDispose(subscription.cancel);
    }

    return initialStatus;
  }

  /// Marks navigation state as authenticated.
  void markAuthenticated() {
    state = AuthNavigationStatus.authenticated;
  }

  /// Marks navigation state as unauthenticated, distinguishing between Login
  /// (existing users or remote mode) and Register (first-time local setup).
  void markUnauthenticated({required bool hasRegisteredUsers}) {
    state = hasRegisteredUsers
        ? AuthNavigationStatus.unauthenticatedHasUsers
        : AuthNavigationStatus.unauthenticatedNoUsers;
  }

  void _handleRemoteAuthEvent(RemoteAuthSessionEvent event) {
    if (!ref.mounted) {
      return;
    }

    switch (event) {
      case RemoteAuthSessionEvent.initialSession:
      case RemoteAuthSessionEvent.tokenRefreshed:
      case RemoteAuthSessionEvent.other:
        // Initial session restoration is owned by SplashScreen; successful token
        // refreshes must not disrupt active UI state or bump session epoch.
        return;

      case RemoteAuthSessionEvent.signedOut:
        if (state != AuthNavigationStatus.authenticated) {
          return;
        }
        if (ref.read(transactionHistoryProvider.exists)) {
          ref.read(transactionHistoryProvider.notifier).clear();
        }
        if (ref.read(cardsProvider.exists)) {
          ref.read(cardsProvider.notifier).clear();
        }
        if (ref.read(activeAccountsProvider.exists)) {
          ref.read(activeAccountsProvider.notifier).clear();
        }
        if (ref.read(accountDashboardProvider.exists)) {
          ref.read(accountDashboardProvider.notifier).clear();
        }
        if (ref.read(adminCapabilityProvider.exists)) {
          ref.read(adminCapabilityProvider.notifier).clear();
        }
        state = AuthNavigationStatus.unauthenticatedHasUsers;

      case RemoteAuthSessionEvent.signedIn:
        if (state == AuthNavigationStatus.unauthenticatedHasUsers ||
            state == AuthNavigationStatus.unauthenticatedNoUsers) {
          ref.read(authSessionEpochProvider.notifier).bump();
          state = AuthNavigationStatus.authenticated;
        }
    }
  }
}

/// Global authentication navigation state provider watched by `GoRouter`.
final authNavigationProvider =
    NotifierProvider<AuthNavigationNotifier, AuthNavigationStatus>(
      AuthNavigationNotifier.new,
    );
