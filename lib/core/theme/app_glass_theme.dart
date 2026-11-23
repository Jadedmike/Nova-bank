import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// Theme extension configuring Nova Bank's Navy & Cyan glassmorphism tokens
/// and reduced-effects blur toggle.
@immutable
class AppGlassTheme extends ThemeExtension<AppGlassTheme> {
  /// Whether `BackdropFilter` blur is enabled on `GlassContainer(useBlur: true)`.
  final bool enableBlur;

  /// Default Gaussian blur sigma when [enableBlur] is true.
  final double blurSigma;

  /// Starting gradient color for translucent glass surfaces.
  final Color glassSurfaceStart;

  /// Ending gradient color for translucent glass surfaces.
  final Color glassSurfaceEnd;

  /// Default resting border color for glass surfaces.
  final Color glassBorder;

  /// Specular cyan-tinted border color for highlighted glass surfaces.
  final Color glassHighlightBorder;

  /// Ambient glow color used by decorative backdrop layers.
  final Color ambientGlowColor;

  const AppGlassTheme({
    this.enableBlur = true,
    this.blurSigma = 14.0,
    this.glassSurfaceStart = AppColors.glassSurfaceStart,
    this.glassSurfaceEnd = AppColors.glassSurfaceEnd,
    this.glassBorder = AppColors.glassBorder,
    this.glassHighlightBorder = AppColors.glassHighlightBorder,
    this.ambientGlowColor = AppColors.glassAmbientGlow,
  });

  /// Default conservative glass theme configuration for Nova Bank.
  static const AppGlassTheme standard = AppGlassTheme();

  @override
  AppGlassTheme copyWith({
    bool? enableBlur,
    double? blurSigma,
    Color? glassSurfaceStart,
    Color? glassSurfaceEnd,
    Color? glassBorder,
    Color? glassHighlightBorder,
    Color? ambientGlowColor,
  }) {
    return AppGlassTheme(
      enableBlur: enableBlur ?? this.enableBlur,
      blurSigma: blurSigma ?? this.blurSigma,
      glassSurfaceStart: glassSurfaceStart ?? this.glassSurfaceStart,
      glassSurfaceEnd: glassSurfaceEnd ?? this.glassSurfaceEnd,
      glassBorder: glassBorder ?? this.glassBorder,
      glassHighlightBorder: glassHighlightBorder ?? this.glassHighlightBorder,
      ambientGlowColor: ambientGlowColor ?? this.ambientGlowColor,
    );
  }

  @override
  AppGlassTheme lerp(covariant ThemeExtension<AppGlassTheme>? other, double t) {
    if (other is! AppGlassTheme) {
      return this;
    }
    return AppGlassTheme(
      enableBlur: t < 0.5 ? enableBlur : other.enableBlur,
      blurSigma: lerpDouble(blurSigma, other.blurSigma, t) ?? blurSigma,
      glassSurfaceStart:
          Color.lerp(glassSurfaceStart, other.glassSurfaceStart, t) ??
          glassSurfaceStart,
      glassSurfaceEnd:
          Color.lerp(glassSurfaceEnd, other.glassSurfaceEnd, t) ??
          glassSurfaceEnd,
      glassBorder: Color.lerp(glassBorder, other.glassBorder, t) ?? glassBorder,
      glassHighlightBorder:
          Color.lerp(glassHighlightBorder, other.glassHighlightBorder, t) ??
          glassHighlightBorder,
      ambientGlowColor:
          Color.lerp(ambientGlowColor, other.ambientGlowColor, t) ??
          ambientGlowColor,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppGlassTheme &&
        other.enableBlur == enableBlur &&
        other.blurSigma == blurSigma &&
        other.glassSurfaceStart == glassSurfaceStart &&
        other.glassSurfaceEnd == glassSurfaceEnd &&
        other.glassBorder == glassBorder &&
        other.glassHighlightBorder == glassHighlightBorder &&
        other.ambientGlowColor == ambientGlowColor;
  }

  @override
  int get hashCode => Object.hash(
    enableBlur,
    blurSigma,
    glassSurfaceStart,
    glassSurfaceEnd,
    glassBorder,
    glassHighlightBorder,
    ambientGlowColor,
  );
}
