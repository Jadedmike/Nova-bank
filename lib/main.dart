import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/app_initializer.dart';
import 'app/backend_mode.dart';
import 'app/providers/banking_providers.dart';
import 'app/providers/locale_provider.dart';
import 'app/providers/onboarding_provider.dart';
import 'l10n/l10n.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await _tryGetSharedPreferences();
  final localeStorage = prefs != null
      ? SharedPreferencesLocaleStorage(prefs)
      : InMemoryLocalePreferencesStorage();
  final onboardingStorage = prefs != null
      ? SharedPreferencesOnboardingStorage(prefs)
      : InMemoryOnboardingPreferencesStorage(initialCompleted: false);
  final savedLocale = await loadSavedLocale(localeStorage);
  final hasCompletedOnboarding = await loadOnboardingCompleted(
    onboardingStorage,
  );

  try {
    final config = AppBackendConfig.fromEnvironment();
    final bootstrap = await AppInitializer.initialize(config: config);
    runApp(
      ProviderScope(
        overrides: [
          backendModeProvider.overrideWithValue(bootstrap.mode),
          localePreferencesStorageProvider.overrideWithValue(localeStorage),
          initialLocaleProvider.overrideWithValue(savedLocale),
          onboardingPreferencesStorageProvider.overrideWithValue(
            onboardingStorage,
          ),
          initialOnboardingCompletedProvider.overrideWithValue(
            hasCompletedOnboarding,
          ),
          if (bootstrap.mockApi != null)
            mockBankingApiProvider.overrideWithValue(bootstrap.mockApi!),
          if (bootstrap.supabaseClient != null)
            supabaseClientProvider.overrideWithValue(bootstrap.supabaseClient!),
        ],
        child: const NovaBankApp(),
      ),
    );
  } catch (error) {
    runApp(
      StartupErrorApp(
        message: formatStartupError(error, savedLocale),
        locale: savedLocale,
      ),
    );
  }
}

Future<SharedPreferences?> _tryGetSharedPreferences() async {
  try {
    return await SharedPreferences.getInstance();
  } on Object {
    return null;
  }
}

/// Formats a startup failure for [StartupErrorApp] using environment-aware
/// sanitization.
///
/// In Release builds ([isReleaseMode] == `true`, defaulting to [kReleaseMode]),
/// always returns the localized non-sensitive generic startup error message
/// without exposing raw exception text, stack traces, URLs, tokens, or internal
/// configuration details.
///
/// In Debug and Profile builds (`isReleaseMode == false`), preserves actionable
/// [ArgumentError] and [StateError] diagnostics for local development.
String formatStartupError(
  Object error,
  Locale locale, {
  bool isReleaseMode = kReleaseMode,
}) {
  final l10n = lookupAppLocalizations(locale);
  if (isReleaseMode) {
    return l10n.startupErrorReleaseGeneric;
  }
  if (error is ArgumentError || error is StateError) {
    return error.toString();
  }
  return l10n.startupErrorGeneric;
}

/// Minimal startup fallback UI shown when backend configuration or
/// initialization fails explicitly before [NovaBankApp] can boot.
class StartupErrorApp extends StatelessWidget {
  final String message;
  final Locale locale;

  const StartupErrorApp({
    super.key,
    required this.message,
    this.locale = AppSupportedLocales.english,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      context.l10n.startupErrorTitle,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(message, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
