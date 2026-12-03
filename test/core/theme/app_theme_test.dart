import 'dart:math' as math;

import 'package:bank_systm/core/theme/app_colors.dart';
import 'package:bank_systm/core/theme/app_glass_theme.dart';
import 'package:bank_systm/core/theme/app_text_styles.dart';
import 'package:bank_systm/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _linearize(double channel) {
  return channel <= 0.04045
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

double _relativeLuminance(Color color) {
  final r = _linearize(color.r);
  final g = _linearize(color.g);
  final b = _linearize(color.b);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

double _contrastRatio(Color foreground, Color background) {
  final l1 = _relativeLuminance(foreground);
  final l2 = _relativeLuminance(background);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('AppColors & WCAG AA contrast', () {
    test('defines approved Nova Premium Fintech palette tokens', () {
      expect(AppColors.background, const Color(0xFF101923));
      expect(AppColors.surface, const Color(0xFF18232E));
      expect(AppColors.surfaceElevated, const Color(0xFF202B34));
      expect(AppColors.secondary, const Color(0xFF145E63));
      expect(AppColors.primary, const Color(0xFFB9F52A));
      expect(AppColors.turquoise, const Color(0xFF35CFC1));
      expect(AppColors.textPrimary, const Color(0xFFF4F8FB));
      expect(AppColors.success, const Color(0xFF22C55E));
      expect(AppColors.danger, const Color(0xFFF87171));
      expect(AppColors.warning, const Color(0xFFFBBF24));
    });

    test('meets WCAG AA 4.5:1 contrast for all normal text pairings', () {
      expect(
        _contrastRatio(AppColors.textPrimary, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textPrimary, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textPrimary, AppColors.surfaceElevated),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textSecondary, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textSecondary, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textMuted, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textMuted, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.onPrimary, AppColors.primary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.onSecondary, AppColors.secondary),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.primary, AppColors.background),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.primary, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.success, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.danger, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.warning, AppColors.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textSecondary, AppColors.surfaceElevated),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.textMuted, AppColors.surfaceElevated),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.success, AppColors.surfaceElevated),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.warning, AppColors.surfaceElevated),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(AppColors.primary, AppColors.surfaceElevated),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        _contrastRatio(AppColors.danger, AppColors.surfaceElevated),
        greaterThanOrEqualTo(3.0),
      );
    });
  });

  group('AppTextStyles & AppTheme.darkTheme', () {
    test('exposes complete typography scale with accessible button color', () {
      expect(AppTextStyles.display.fontSize, 34);
      expect(AppTextStyles.appTitle.fontSize, 28);
      expect(AppTextStyles.screenTitle.fontSize, 24);
      expect(AppTextStyles.sectionTitle.fontSize, 18);
      expect(AppTextStyles.cardTitle.fontSize, 16);
      expect(AppTextStyles.body.fontSize, 16);
      expect(AppTextStyles.bodySecondary.fontSize, 14);
      expect(AppTextStyles.caption.fontSize, 12);
      expect(AppTextStyles.button.fontSize, 16);
      expect(AppTextStyles.button.fontWeight, FontWeight.w600);
      expect(AppTextStyles.button.color, AppColors.onPrimary);
      expect(AppTextStyles.balance.fontSize, 32);
      expect(AppTextStyles.accountId.fontSize, 14);
    });

    test('configures darkTheme components centrally', () {
      final theme = AppTheme.darkTheme;
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, AppColors.background);
      expect(theme.colorScheme.primary, AppColors.primary);
      expect(theme.colorScheme.onPrimary, AppColors.onPrimary);
      expect(theme.colorScheme.secondary, AppColors.secondary);
      expect(theme.colorScheme.onSecondary, AppColors.onSecondary);
      expect(theme.colorScheme.surface, AppColors.surface);
      expect(theme.colorScheme.error, AppColors.danger);
      expect(theme.textTheme.labelLarge?.color, AppColors.textPrimary);
      expect(theme.appBarTheme.backgroundColor, AppColors.background);
      expect(theme.cardTheme.color, AppColors.surface);
      expect(theme.dialogTheme.backgroundColor, AppColors.surfaceElevated);
      expect(theme.snackBarTheme.backgroundColor, AppColors.surfaceElevated);
      expect(theme.dividerTheme.color, AppColors.divider);
      expect(theme.iconTheme.color, AppColors.textPrimary);
      expect(theme.inputDecorationTheme.filled, isTrue);

      final buttonStyle = theme.elevatedButtonTheme.style;
      expect(buttonStyle, isNotNull);
      expect(buttonStyle?.backgroundColor?.resolve({}), AppColors.primary);
      expect(buttonStyle?.foregroundColor?.resolve({}), AppColors.onPrimary);
      expect(buttonStyle?.textStyle?.resolve({}), AppTextStyles.button);
      expect(theme.textButtonTheme.style, isNotNull);
      expect(theme.extension<AppGlassTheme>(), AppGlassTheme.standard);
    });
  });

  group('AppGlassTheme', () {
    test('defines conservative default tokens and equality', () {
      const glass = AppGlassTheme();
      expect(glass.enableBlur, isTrue);
      expect(glass.blurSigma, 14.0);
      expect(glass.glassSurfaceStart, AppColors.glassSurfaceStart);
      expect(glass.glassSurfaceEnd, AppColors.glassSurfaceEnd);
      expect(glass.glassBorder, AppColors.glassBorder);
      expect(glass.glassHighlightBorder, AppColors.glassHighlightBorder);
      expect(glass.ambientGlowColor, AppColors.glassAmbientGlow);
      expect(glass, AppGlassTheme.standard);
      expect(glass.hashCode, AppGlassTheme.standard.hashCode);
    });

    test('copyWith updates only requested fields', () {
      const base = AppGlassTheme.standard;
      final updated = base.copyWith(
        enableBlur: false,
        blurSigma: 8.0,
        glassBorder: AppColors.primary,
      );

      expect(updated.enableBlur, isFalse);
      expect(updated.blurSigma, 8.0);
      expect(updated.glassBorder, AppColors.primary);
      expect(updated.glassSurfaceStart, base.glassSurfaceStart);
      expect(updated.glassSurfaceEnd, base.glassSurfaceEnd);
      expect(updated.glassHighlightBorder, base.glassHighlightBorder);
      expect(updated.ambientGlowColor, base.ambientGlowColor);
    });

    test('lerp interpolates between themes and handles null', () {
      const a = AppGlassTheme(
        enableBlur: false,
        blurSigma: 10.0,
        glassSurfaceStart: Color(0xFF000000),
      );
      const b = AppGlassTheme(
        enableBlur: true,
        blurSigma: 20.0,
        glassSurfaceStart: Color(0xFFFFFFFF),
      );

      final mid = a.lerp(b, 0.5);
      expect(mid.enableBlur, isTrue);
      expect(mid.blurSigma, 15.0);
      expect(
        mid.glassSurfaceStart,
        Color.lerp(a.glassSurfaceStart, b.glassSurfaceStart, 0.5),
      );
      expect(a.lerp(null, 0.5), a);
    });
  });
}
