import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'breakpoints.dart';

/// Pure layout calculations for responsive horizontal centering without nested
/// scroll views.
class ResponsiveContentLayout {
  ResponsiveContentLayout._();

  /// Effective maximum content width for [sizeClass], optionally clamped by
  /// [maxWidth].
  static double effectiveMaxWidth(
    ScreenSizeClass sizeClass, {
    double? maxWidth,
  }) {
    final bandMax = sizeClass.maxContentWidth;
    if (maxWidth == null) return bandMax;
    if (!bandMax.isFinite) return maxWidth;
    return math.min(bandMax, maxWidth);
  }

  /// Computes symmetric horizontal padding so content inside a full-width
  /// [CustomScrollView] stays centered and never exceeds the effective maximum
  /// width while shrinking naturally on narrow viewports.
  static double horizontalPadding({
    required double availableWidth,
    required ScreenSizeClass sizeClass,
    double? maxWidth,
    double minPadding = ResponsiveBreakpoints.defaultHorizontalPadding,
  }) {
    final cap = effectiveMaxWidth(sizeClass, maxWidth: maxWidth);
    if (!cap.isFinite) return minPadding;

    final maxWithPadding = cap + (minPadding * 2);
    if (availableWidth <= maxWithPadding) {
      return minPadding;
    }
    return (availableWidth - cap) / 2;
  }

  /// Actual inner content width available inside [horizontalPadding].
  static double innerContentWidth({
    required double availableWidth,
    required ScreenSizeClass sizeClass,
    double? maxWidth,
    double minPadding = ResponsiveBreakpoints.defaultHorizontalPadding,
  }) {
    final padding = horizontalPadding(
      availableWidth: availableWidth,
      sizeClass: sizeClass,
      maxWidth: maxWidth,
      minPadding: minPadding,
    );
    return math.max(0.0, availableWidth - (padding * 2));
  }
}

/// Reusable centered, width-constrained container for non-sliver content.
class ResponsiveContentWidth extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  final EdgeInsetsGeometry padding;

  const ResponsiveContentWidth({
    super.key,
    required this.child,
    this.maxWidth,
    this.padding = const EdgeInsets.symmetric(
      horizontal: ResponsiveBreakpoints.defaultHorizontalPadding,
    ),
  });

  @override
  Widget build(BuildContext context) {
    final sizeClass = ResponsiveBreakpoints.of(context);
    final cap = ResponsiveContentLayout.effectiveMaxWidth(
      sizeClass,
      maxWidth: maxWidth,
    );

    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: cap),
          child: child,
        ),
      ),
    );
  }
}

/// Applies responsive width constraints to financial [AlertDialog] content.
///
/// On Medium and wider viewports, targets a comfortable 360–440px content
/// width when sufficient space is available. On narrow or short viewports,
/// shrinks naturally without forcing a minimum width that could overflow.
///
/// Uses [MediaQuery.sizeOf] rather than [LayoutBuilder] because [AlertDialog]
/// measures its content using intrinsic dimensions.
class ResponsiveDialogContent extends StatelessWidget {
  static const double _dialogHorizontalChrome = 128.0;

  final Widget child;

  const ResponsiveDialogContent({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final windowSize = MediaQuery.sizeOf(context);
    final viewPadding = MediaQuery.paddingOf(context);
    final sizeClass = ResponsiveBreakpoints.fromWidth(windowSize.width);

    final availableWidth = math.max(
      0.0,
      windowSize.width - viewPadding.horizontal - _dialogHorizontalChrome,
    );

    final double maxWidth = math.min(
      availableWidth,
      ResponsiveBreakpoints.dialogMaxWidth,
    );
    final double minWidth =
        sizeClass.isCompact ||
            availableWidth < ResponsiveBreakpoints.dialogMinWidth
        ? 0.0
        : math.min(ResponsiveBreakpoints.dialogMinWidth, maxWidth);

    return ConstrainedBox(
      constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
      child: SingleChildScrollView(child: child),
    );
  }
}
