import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';

/// Static Navy & Cyan atmospheric backdrop for glassmorphic screens.
///
/// Purely decorative: excluded from semantics, does not intercept gestures,
/// and avoids animations or [BackdropFilter].
class AmbientBackground extends StatelessWidget {
  final Widget child;

  const AmbientBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Stack(
      fit: StackFit.passthrough,
      children: <Widget>[
        Positioned.fill(
          child: ExcludeSemantics(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: const BoxDecoration(color: AppColors.background),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(-0.8, -0.75),
                      radius: 1.15,
                      colors: <Color>[
                        glassTheme.ambientGlowColor,
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment(0.85, 0.75),
                        radius: 1.0,
                        colors: <Color>[
                          AppColors.glassAmbientCyanGlow,
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
