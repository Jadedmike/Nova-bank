import 'package:material_ui/material_ui.dart';

/// Centralized color tokens for the Nova Premium Fintech visual identity.
///
/// Built on a Deep Navy foundation (`#101923`) with Elevated Surfaces
/// (`#202B34`), Turquoise (`#35CFC1`) / Deep Teal accents, and controlled
/// Neon Lime (`#B9F52A`) highlights, all meeting WCAG AA contrast.
class AppColors {
  AppColors._();

  // Core Nova Premium Fintech palette
  static const Color navy = Color(0xFF101923);
  static const Color royalNavy = Color(0xFF18232E);
  static const Color elevatedNavy = Color(0xFF202B34);
  static const Color oceanBlue = Color(0xFF145E63);
  static const Color cyan = Color(0xFF35CFC1);
  static const Color turquoise = cyan;
  static const Color neonLime = Color(0xFFB9F52A);
  static const Color iceWhite = Color(0xFFF4F8FB);

  // Card gradient tokens (turquoise / deep teal hero & dark secondary card)
  static const Color cardTealStart = Color(0xFF13404B);
  static const Color cardTealMid = Color(0xFF1A6A70);
  static const Color cardTealEnd = Color(0xFF2BB5A8);
  static const Color cardDarkStart = Color(0xFF1E2B37);
  static const Color cardDarkEnd = Color(0xFF121C26);

  // Surfaces
  static const Color background = navy;
  static const Color surface = royalNavy;
  static const Color surfaceSecondary = Color(0xFF141F2B);
  static const Color surfaceElevated = elevatedNavy;

  // Accents
  static const Color primary = neonLime;
  static const Color primaryAccent = neonLime;
  static const Color onPrimary = navy;

  static const Color secondary = oceanBlue;
  static const Color secondaryAccent = turquoise;
  static const Color onSecondary = iceWhite;

  // Text colors (all >= 4.5:1 contrast on background, surface, surfaceElevated)
  static const Color textPrimary = iceWhite;
  static const Color textSecondary = Color(0xFFB4C2CE);
  static const Color textMuted = Color(0xFF94A6B6);

  // Action / semantic status colors
  static const Color success = Color(0xFF22C55E);
  static const Color danger = Color(0xFFF87171);
  static const Color warning = Color(0xFFFBBF24);

  // Borders & dividers
  static const Color border = Color(0xFF2B3A47);
  static const Color divider = Color(0xFF22303C);

  // Controlled translucent surface tokens (subtle depth, no excessive glow)
  static const Color glassSurfaceStart = Color(0xEB202B34);
  static const Color glassSurfaceEnd = Color(0xD918232E);
  static const Color glassSurfaceElevated = Color(0xF518232E);
  static const Color glassBorder = Color(0x3394A6B6);
  static const Color glassHighlightBorder = Color(0x4D35CFC1);
  static const Color glassAmbientGlow = Color(0x1F145E63);
  static const Color glassAmbientCyanGlow = Color(0x1435CFC1);
  static const Color glassShadow = Color(0x66060B11);
}
