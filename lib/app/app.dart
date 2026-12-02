import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_theme.dart';
import '../l10n/l10n.dart';
import 'providers/locale_provider.dart';
import 'router/app_router.dart';

class NovaBankApp extends ConsumerWidget {
  final ThemeData? theme;

  const NovaBankApp({super.key, this.theme});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final locale = ref.watch(appLocaleProvider);

    return MaterialApp.router(
      title: 'Nova Bank',
      debugShowCheckedModeBanner: false,
      theme: theme ?? AppTheme.darkTheme,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      routerConfig: router,
    );
  }
}
