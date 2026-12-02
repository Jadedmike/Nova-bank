import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Supported application locales (`en` LTR default and `ar` RTL).
abstract final class AppSupportedLocales {
  static const Locale english = Locale('en');
  static const Locale arabic = Locale('ar');

  static const List<Locale> values = <Locale>[english, arabic];

  /// Resolves [languageCode] to a supported [Locale], or `null` if unknown.
  static Locale? tryParse(String? languageCode) {
    final normalized = languageCode?.trim().toLowerCase();
    return switch (normalized) {
      'en' => english,
      'ar' => arabic,
      _ => null,
    };
  }
}

/// Lightweight local storage abstraction for persisting the user's selected
/// display language without coupling presentation state to platform plugins or
/// Supabase backend storage.
abstract interface class LocalePreferencesStorage {
  Future<String?> readLanguageCode();

  Future<void> writeLanguageCode(String languageCode);
}

/// `SharedPreferences`-backed implementation of [LocalePreferencesStorage].
final class SharedPreferencesLocaleStorage implements LocalePreferencesStorage {
  static const String localeKey = 'nova_bank_locale_code';

  final SharedPreferences _preferences;

  const SharedPreferencesLocaleStorage(this._preferences);

  @override
  Future<String?> readLanguageCode() async {
    return _preferences.getString(localeKey);
  }

  @override
  Future<void> writeLanguageCode(String languageCode) async {
    await _preferences.setString(localeKey, languageCode);
  }
}

/// Default in-memory storage used in isolated unit/widget tests or when local
/// preferences are unavailable.
final class InMemoryLocalePreferencesStorage
    implements LocalePreferencesStorage {
  String? _languageCode;

  InMemoryLocalePreferencesStorage({String? initialLanguageCode})
    : _languageCode = initialLanguageCode;

  @override
  Future<String?> readLanguageCode() async => _languageCode;

  @override
  Future<void> writeLanguageCode(String languageCode) async {
    _languageCode = languageCode;
  }
}

/// Loads the persisted supported [Locale], falling back safely to
/// [AppSupportedLocales.english].
Future<Locale> loadSavedLocale(LocalePreferencesStorage storage) async {
  try {
    final savedCode = await storage.readLanguageCode();
    return AppSupportedLocales.tryParse(savedCode) ??
        AppSupportedLocales.english;
  } on Object {
    return AppSupportedLocales.english;
  }
}

/// Local storage provider used by [AppLocaleNotifier].
final localePreferencesStorageProvider = Provider<LocalePreferencesStorage>((
  ref,
) {
  return InMemoryLocalePreferencesStorage();
});

/// Initial locale resolved before app boot and overridable at root
/// [ProviderScope].
final initialLocaleProvider = Provider<Locale>((ref) {
  return AppSupportedLocales.english;
});

/// Manages the active display [Locale] and persists user selections locally.
class AppLocaleNotifier extends Notifier<Locale> {
  @override
  Locale build() {
    return ref.watch(initialLocaleProvider);
  }

  /// Updates the active locale if [locale] is supported and persists it.
  Future<void> setLocale(Locale locale) async {
    final resolved = AppSupportedLocales.tryParse(locale.languageCode);
    if (resolved == null || resolved == state) {
      return;
    }
    state = resolved;
    try {
      await ref
          .read(localePreferencesStorageProvider)
          .writeLanguageCode(resolved.languageCode);
    } on Object {
      // Ignore persistence write errors so language switching remains responsive.
    }
  }
}

/// Global display locale provider watched by [NovaBankApp].
final appLocaleProvider = NotifierProvider<AppLocaleNotifier, Locale>(
  AppLocaleNotifier.new,
);
