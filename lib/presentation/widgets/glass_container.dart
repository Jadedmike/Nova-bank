import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_glass_theme.dart';

/// Reusable translucent glass surface supporting optional [BackdropFilter] blur
/// with automatic fallback when blur is disabled via [AppGlassTheme].
class GlassContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadiusGeometry borderRadius;
  final double? width;
  final double? height;
  final bool useBlur;
  final double? blurSigma;
  final Gradient? gradient;
  final Color? borderColor;
  final List<BoxShadow>? boxShadow;

  const GlassContainer({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.width,
    this.height,
    this.useBlur = false,
    this.blurSigma,
    this.gradient,
    this.borderColor,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;
    final effectiveGradient =
        gradient ??
        LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            glassTheme.glassSurfaceStart,
            glassTheme.glassSurfaceEnd,
          ],
        );
    final effectiveBorder = Border.all(
      color: borderColor ?? glassTheme.glassBorder,
    );
    final effectiveSigma = (blurSigma ?? glassTheme.blurSigma).clamp(0.0, 30.0);
    final shouldBlur = useBlur && glassTheme.enableBlur && effectiveSigma > 0;

    if (!shouldBlur) {
      return Container(
        width: width,
        height: height,
        margin: margin,
        padding: padding,
        decoration: BoxDecoration(
          gradient: effectiveGradient,
          borderRadius: borderRadius,
          border: effectiveBorder,
          boxShadow: boxShadow,
        ),
        child: child,
      );
    }

    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: effectiveGradient,
        borderRadius: borderRadius,
        border: effectiveBorder,
      ),
      child: padding != null ? Padding(padding: padding!, child: child) : child,
    );

    content = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: effectiveSigma,
          sigmaY: effectiveSigma,
        ),
        child: content,
      ),
    );

    if (width != null ||
        height != null ||
        margin != null ||
        boxShadow != null) {
      content = Container(
        width: width,
        height: height,
        margin: margin,
        decoration: boxShadow != null
            ? BoxDecoration(borderRadius: borderRadius, boxShadow: boxShadow)
            : null,
        child: content,
      );
    }

    return content;
  }
}
