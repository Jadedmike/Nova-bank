import 'package:material_ui/material_ui.dart';

/// Material 3-aligned viewport width bands for NOVA BANK responsive layouts.
enum ScreenSizeClass { compact, medium, expanded, large }

/// Single source of truth for responsive breakpoints and layout dimensions.
class ResponsiveBreakpoints {
  ResponsiveBreakpoints._();

  /// Width threshold where Medium (tablet / rail) layout begins.
  static const double medium = 600.0;

  /// Width threshold where Expanded (large tablet / multi-column) layout begins.
  static const double expanded = 840.0;

  /// Width threshold where Large (laptop / desktop) layout begins.
  static const double large = 1200.0;

  /// Maximum centered content width per viewport band.
  static const double mediumMaxContentWidth = 720.0;
  static const double expandedMaxContentWidth = 900.0;
  static const double largeMaxContentWidth = 1040.0;

  /// Comfortable reading maximums for single-column list/detail tabs.
  static const double activityMaxContentWidth = 760.0;
  static const double accountMaxContentWidth = 680.0;

  /// Minimum available content width (after navigation rail and horizontal
  /// padding) required to display Home's two-column layout.
  static const double homeTwoColumnMinContentWidth = 680.0;

  /// Maximum width for individual financial action tiles on wide layouts.
  static const double actionTileMaxWidth = 200.0;

  /// Target width bounds for financial dialogs on Medium+ layouts.
  static const double dialogMinWidth = 360.0;
  static const double dialogMaxWidth = 440.0;

  /// Default horizontal outer padding for dashboard content.
  static const double defaultHorizontalPadding = 24.0;

  /// Navigation rail widths for Medium and Expanded/Large layouts.
  static const double mediumRailWidth = 72.0;
  static const double expandedRailWidth = 88.0;

  /// Resolves the [ScreenSizeClass] for an explicit [width].
  static ScreenSizeClass fromWidth(double width) {
    if (width < medium) return ScreenSizeClass.compact;
    if (width < expanded) return ScreenSizeClass.medium;
    if (width < large) return ScreenSizeClass.expanded;
    return ScreenSizeClass.large;
  }

  /// Resolves the [ScreenSizeClass] from the current window size via
  /// [MediaQuery.sizeOf].
  static ScreenSizeClass of(BuildContext context) {
    return fromWidth(MediaQuery.sizeOf(context).width);
  }
}

extension ScreenSizeClassX on ScreenSizeClass {
  bool get isCompact => this == ScreenSizeClass.compact;
  bool get isMedium => this == ScreenSizeClass.medium;
  bool get isExpanded => this == ScreenSizeClass.expanded;
  bool get isLarge => this == ScreenSizeClass.large;

  /// Uses [NavigationRail] on Medium, Expanded, and Large layouts;
  /// uses [NavigationBar] on Compact layouts.
  bool get usesNavigationRail => !isCompact;

  /// Displays all destination labels in the [NavigationRail] on Expanded and
  /// Large layouts; shows only the selected label on Medium.
  bool get showsAllRailLabels => isExpanded || isLarge;

  /// Places the Logout action at the bottom of the [NavigationRail] on
  /// Expanded and Large layouts instead of duplicating it in tab headers.
  bool get placesLogoutInRail => isExpanded || isLarge;

  /// Displays an explicit Refresh action button in tab headers for mouse and
  /// desktop/web ergonomics on Medium, Expanded, and Large layouts.
  bool get showsDesktopRefreshButton => !isCompact;

  /// Default maximum centered content width for this viewport band.
  double get maxContentWidth {
    return switch (this) {
      ScreenSizeClass.compact => double.infinity,
      ScreenSizeClass.medium => ResponsiveBreakpoints.mediumMaxContentWidth,
      ScreenSizeClass.expanded => ResponsiveBreakpoints.expandedMaxContentWidth,
      ScreenSizeClass.large => ResponsiveBreakpoints.largeMaxContentWidth,
    };
  }
}
