import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lightweight local storage abstraction for persisting first-launch onboarding
/// completion independently of authentication state.
abstract interface class OnboardingPreferencesStorage {
  Future<bool?> readOnboardingCompleted();

  Future<void> writeOnboardingCompleted(bool completed);
}

/// `SharedPreferences`-backed implementation of [OnboardingPreferencesStorage].
final class SharedPreferencesOnboardingStorage
    implements OnboardingPreferencesStorage {
  static const String onboardingCompletedKey = 'nova_bank_onboarding_completed';

  final SharedPreferences _preferences;

  const SharedPreferencesOnboardingStorage(this._preferences);

  @override
  Future<bool?> readOnboardingCompleted() async {
    return _preferences.getBool(onboardingCompletedKey);
  }

  @override
  Future<void> writeOnboardingCompleted(bool completed) async {
    await _preferences.setBool(onboardingCompletedKey, completed);
  }
}

/// Default in-memory storage used in isolated unit/widget tests or when local
/// preferences are unavailable.
final class InMemoryOnboardingPreferencesStorage
    implements OnboardingPreferencesStorage {
  bool? _completed;

  InMemoryOnboardingPreferencesStorage({bool? initialCompleted})
    : _completed = initialCompleted;

  @override
  Future<bool?> readOnboardingCompleted() async => _completed;

  @override
  Future<void> writeOnboardingCompleted(bool completed) async {
    _completed = completed;
  }
}

/// Loads persisted onboarding completion, defaulting to `false` on a fresh
/// install or storage read failure so genuinely new users see Get Started.
Future<bool> loadOnboardingCompleted(
  OnboardingPreferencesStorage storage,
) async {
  try {
    return await storage.readOnboardingCompleted() ?? false;
  } on Object {
    return false;
  }
}

/// Local storage provider used by [OnboardingNotifier].
final onboardingPreferencesStorageProvider =
    Provider<OnboardingPreferencesStorage>((ref) {
      return InMemoryOnboardingPreferencesStorage(initialCompleted: true);
    });

/// Initial onboarding completion flag resolved before app boot and overridden
/// at the root [ProviderScope] in `main.dart`.
///
/// Defaults to `true` in isolated unit/widget tests that construct
/// [ProviderScope] directly without `main.dart`; production startup in
/// `main.dart` overrides this with the actual persisted flag (`false` on first
/// launch).
final initialOnboardingCompletedProvider = Provider<bool>((ref) {
  return true;
});

/// Manages whether the user has completed first-launch onboarding.
///
/// Onboarding completion is intentionally decoupled from authentication state:
/// logging out or session expiration never resets onboarding completion.
class OnboardingNotifier extends Notifier<bool> {
  @override
  bool build() {
    return ref.watch(initialOnboardingCompletedProvider);
  }

  /// Marks onboarding complete and persists the flag locally.
  Future<void> completeOnboarding() async {
    if (state) return;
    state = true;
    try {
      await ref
          .read(onboardingPreferencesStorageProvider)
          .writeOnboardingCompleted(true);
    } on Object {
      // Keep onboarding transition responsive even if local storage fails.
    }
  }
}

/// Global onboarding completion provider watched by `GoRouter`.
final onboardingProvider = NotifierProvider<OnboardingNotifier, bool>(
  OnboardingNotifier.new,
);
