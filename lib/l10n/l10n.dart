import 'package:material_ui/material_ui.dart';

import 'generated/app_localizations.dart';

export 'generated/app_localizations.dart';

/// Localization delegates combining [AppLocalizations.delegate] with
/// `material_ui`'s [GlobalMaterialLocalizations.delegates] so Material and
/// Cupertino widgets resolve supported locales cleanly in Flutter 3.50+.
final List<LocalizationsDelegate<dynamic>> appLocalizationsDelegates =
    List<LocalizationsDelegate<dynamic>>.unmodifiable(
      <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
    );

/// Convenient presentation accessor for [AppLocalizations].
///
/// Falls back to English when a widget is mounted in an isolated test harness
/// without localization delegates.
extension AppLocalizationsX on BuildContext {
  AppLocalizations get l10n =>
      AppLocalizations.of(this) ?? lookupAppLocalizations(const Locale('en'));
}
