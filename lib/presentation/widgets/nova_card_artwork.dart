import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';

/// Custom painter rendering subtle, dimensional turquoise geometric arcs and
/// wave contours inspired by modern fintech card art.
///
/// Purely local Flutter rendering — requires no network assets.
class NovaCardPatternPainter extends CustomPainter {
  final Color primaryLineColor;
  final Color secondaryGlowColor;
  final double seedOffset;

  const NovaCardPatternPainter({
    this.primaryLineColor = const Color(0x3335CFC1),
    this.secondaryGlowColor = const Color(0x26B9F52A),
    this.seedOffset = 0.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final arcPaint = Paint()
      ..color = primaryLineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;

    final centerA = Offset(
      size.width * (0.86 + seedOffset * 0.04),
      size.height * 0.18,
    );
    for (var i = 1; i <= 4; i++) {
      canvas.drawCircle(centerA, size.height * (0.28 * i), arcPaint);
    }

    final wavePaint = Paint()
      ..color = primaryLineColor.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;

    final wavePath = Path()
      ..moveTo(0, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.32,
        size.height * 0.42,
        size.width * 0.65,
        size.height * 0.68,
      )
      ..quadraticBezierTo(
        size.width * 0.85,
        size.height * 0.84,
        size.width,
        size.height * 0.54,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(wavePath, wavePaint);

    final accentOrb = Paint()
      ..shader =
          RadialGradient(
            colors: <Color>[secondaryGlowColor, Colors.transparent],
          ).createShader(
            Rect.fromCircle(
              center: Offset(size.width * 0.15, size.height * 0.88),
              radius: size.width * 0.42,
            ),
          );
    canvas.drawRect(Offset.zero & size, accentOrb);
  }

  @override
  bool shouldRepaint(covariant NovaCardPatternPainter oldDelegate) {
    return oldDelegate.primaryLineColor != primaryLineColor ||
        oldDelegate.secondaryGlowColor != secondaryGlowColor ||
        oldDelegate.seedOffset != seedOffset;
  }
}

/// Decorative overlapping two-card Nova Bank hero composition for the
/// first-launch Get Started screen.
///
/// Displays only brand identity (`NOVA BANK`) and decorative geometry — never
/// real card numbers, CVVs, or sensitive account credentials.
class NovaBankHeroCards extends StatelessWidget {
  const NovaBankHeroCards({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 340.0;
        final cardWidth = math.min(maxWidth * 0.84, 300.0);
        final cardHeight = cardWidth * 0.61;
        final stageHeight = cardHeight + 62.0;

        Widget buildStack(double t) {
          final backAngle = -0.11 * t;
          final frontAngle = 0.055 * t;
          final lift = (1.0 - t) * 18.0;

          return SizedBox(
            width: maxWidth,
            height: stageHeight,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: <Widget>[
                // Back elevated dark card
                Positioned(
                  top: 6 + lift,
                  child: Transform.translate(
                    offset: Offset(-cardWidth * 0.07, 0),
                    child: Transform.rotate(
                      angle: backAngle,
                      child: _NovaDecorativeCard(
                        width: cardWidth,
                        height: cardHeight,
                        tierLabel: l10n.novaVirtualCard,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            AppColors.cardDarkStart,
                            AppColors.cardDarkEnd,
                          ],
                        ),
                        borderColor: AppColors.border,
                        patternColor: const Color(0x2E35CFC1),
                        accentDotColor: AppColors.turquoise,
                        seedOffset: -1.0,
                      ),
                    ),
                  ),
                ),
                // Front signature turquoise gradient card
                Positioned(
                  bottom: 4 - lift * 0.5,
                  child: Transform.translate(
                    offset: Offset(cardWidth * 0.06, 0),
                    child: Transform.rotate(
                      angle: frontAngle,
                      child: _NovaDecorativeCard(
                        width: cardWidth,
                        height: cardHeight,
                        tierLabel: l10n.novaPremierCard,
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: <Color>[
                            AppColors.cardTealStart,
                            AppColors.cardTealMid,
                            AppColors.cardTealEnd,
                          ],
                        ),
                        borderColor: const Color(0x6635CFC1),
                        patternColor: const Color(0x40F4F8FB),
                        accentDotColor: AppColors.neonLime,
                        seedOffset: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        if (disableAnimations) {
          return buildStack(1.0);
        }

        return TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 520),
          curve: Curves.easeOutCubic,
          builder: (context, value, _) {
            return Opacity(opacity: value, child: buildStack(value));
          },
        );
      },
    );
  }
}

class _NovaDecorativeCard extends StatelessWidget {
  final double width;
  final double height;
  final String tierLabel;
  final Gradient gradient;
  final Color borderColor;
  final Color patternColor;
  final Color accentDotColor;
  final double seedOffset;

  const _NovaDecorativeCard({
    required this.width,
    required this.height,
    required this.tierLabel,
    required this.gradient,
    required this.borderColor,
    required this.patternColor,
    required this.accentDotColor,
    required this.seedOffset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        gradient: gradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor, width: 1.1),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: AppColors.glassShadow,
            blurRadius: 24,
            offset: Offset(0, 14),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: Stack(
          children: <Widget>[
            Positioned.fill(
              child: CustomPaint(
                painter: NovaCardPatternPainter(
                  primaryLineColor: patternColor,
                  secondaryGlowColor: accentDotColor.withValues(alpha: 0.16),
                  seedOffset: seedOffset,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(18),
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.25,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: accentDotColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'NOVA BANK',
                                  textDirection: TextDirection.ltr,
                                  style: AppTextStyles.caption.copyWith(
                                    color: AppColors.iceWhite,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.wifi_rounded,
                          size: 18,
                          color: AppColors.iceWhite,
                        ),
                      ],
                    ),
                    // Minimal metallic EMV chip + tier label (no sensitive numbers)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: <Widget>[
                        Container(
                          width: 34,
                          height: 24,
                          decoration: BoxDecoration(
                            color: const Color(0x33F4F8FB),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0x66F4F8FB),
                              width: 1,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            tierLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.caption.copyWith(
                              color: AppColors.iceWhite.withValues(alpha: 0.85),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
