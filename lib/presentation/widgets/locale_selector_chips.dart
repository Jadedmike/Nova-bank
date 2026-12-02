import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers/locale_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';

/// Bilingual language switcher chips shared between the Account tab and pre-auth
/// screens without adding button or glass wrappers.
class LocaleSelectorChips extends StatelessWidget {
  const LocaleSelectorChips({
    super.key,
    required this.selectedLocale,
    required this.onLocaleChanged,
    this.compact = false,
  });

  final Locale selectedLocale;
  final ValueChanged<Locale> onLocaleChanged;

  /// When `true`, renders tighter chips suitable for pre-auth headers.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Wrap(
      spacing: compact ? 8 : 10,
      runSpacing: 8,
      children: <Widget>[
        _buildChip(
          label: l10n.languageEnglish,
          isSelected:
              selectedLocale.languageCode ==
              AppSupportedLocales.english.languageCode,
          onSelected: () => onLocaleChanged(AppSupportedLocales.english),
          glassTheme: glassTheme,
        ),
        _buildChip(
          label: l10n.languageArabic,
          isSelected:
              selectedLocale.languageCode ==
              AppSupportedLocales.arabic.languageCode,
          onSelected: () => onLocaleChanged(AppSupportedLocales.arabic),
          glassTheme: glassTheme,
        ),
      ],
    );
  }

  Widget _buildChip({
    required String label,
    required bool isSelected,
    required VoidCallback onSelected,
    required AppGlassTheme glassTheme,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: AppTextStyles.bodySecondary.copyWith(
          fontSize: compact ? 12 : null,
          color: isSelected ? AppColors.onSecondary : AppColors.textPrimary,
          fontWeight: FontWeight.w600,
        ),
      ),
      selected: isSelected,
      showCheckmark: false,
      materialTapTargetSize: compact
          ? MaterialTapTargetSize.shrinkWrap
          : MaterialTapTargetSize.padded,
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      selectedColor: AppColors.secondary,
      backgroundColor: AppColors.surface,
      side: BorderSide(
        color: isSelected ? AppColors.secondary : glassTheme.glassBorder,
      ),
      onSelected: (_) => onSelected(),
    );
  }
}

/// Riverpod-connected wrapper around [LocaleSelectorChips] for screens backed
/// by [appLocaleProvider].
class AppLocaleSelectorChips extends ConsumerWidget {
  const AppLocaleSelectorChips({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentLocale = ref.watch(appLocaleProvider);

    return LocaleSelectorChips(
      selectedLocale: currentLocale,
      compact: compact,
      onLocaleChanged: (locale) {
        ref.read(appLocaleProvider.notifier).setLocale(locale);
      },
    );
  }
}
