import 'package:material_ui/material_ui.dart';

class AppColors {
  AppColors._();

  // Core Navy & Cyan palette
  static const Color navy = Color(0xFF101B36);
  static const Color royalNavy = Color(0xFF172B50);
  static const Color elevatedNavy = Color(0xFF1E3560);
  static const Color oceanBlue = Color(0xFF176B9B);
  static const Color cyan = Color(0xFF22A6D5);
  static const Color iceWhite = Color(0xFFEAF5FC);

  // Surfaces
  static const Color background = navy;
  static const Color surface = royalNavy;
  static const Color surfaceSecondary = Color(0xFF142444);
  static const Color surfaceElevated = elevatedNavy;

  // Accents
  static const Color primary = cyan;
  static const Color primaryAccent = cyan;
  static const Color onPrimary = navy;

  static const Color secondary = oceanBlue;
  static const Color secondaryAccent = oceanBlue;
  static const Color onSecondary = iceWhite;

  // Text colors
  static const Color textPrimary = iceWhite;
  static const Color textSecondary = Color(0xFFB8CCE0);
  static const Color textMuted = Color(0xFF8FA8C8);

  // Action / semantic status colors
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFF87171);
  static const Color warning = Color(0xFFFBBF24);

  // Borders & dividers
  static const Color border = Color(0xFF2A4370);
  static const Color divider = Color(0xFF22375E);

  // Additive glassmorphism tokens (preserving Navy & Cyan identity)
  /// Top-left translucent glass fill (~65% opacity elevatedNavy) for depth.
  static const Color glassSurfaceStart = Color(0xA61E3560);

  /// Bottom-right translucent glass fill (~45% opacity royalNavy).
  static const Color glassSurfaceEnd = Color(0x73172B50);

  /// High-opacity glass surface (~92% opacity elevatedNavy) for dense overlays/dialogs.
  static const Color glassSurfaceElevated = Color(0xEB1E3560);

  /// Subtle translucent border (~18% opacity muted slate) for resting glass edges.
  static const Color glassBorder = Color(0x2E8FA8C8);

  /// Specular cyan-tinted border (~25% opacity cyan) for highlighted glass edges.
  static const Color glassHighlightBorder = Color(0x4022A6D5);

  /// Primary ocean-blue ambient glow (~15% opacity) for static backdrop depth.
  static const Color glassAmbientGlow = Color(0x26176B9B);

  /// Secondary cyan ambient glow (~10% opacity) for subtle atmospheric highlights.
  static const Color glassAmbientCyanGlow = Color(0x1A22A6D5);

  /// Soft deep-navy shadow (~35% opacity) for floating glass surfaces.
  static const Color glassShadow = Color(0x59070D1D);
}
