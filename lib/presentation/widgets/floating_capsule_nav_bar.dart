import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';

/// Floating, pill-shaped frosted-glass navigation capsule wrapping Material 3
/// [NavigationBar] with a subtle circular Neon Lime interaction indicator that
/// follows horizontal pointer interaction and settles on the selected tab.
///
/// Preserves native tap-to-select, keyboard navigation, semantics, and RTL/LTR
/// mirroring without gesture arena conflicts.
class FloatingCapsuleNavBar extends StatefulWidget {
  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;
  final AppGlassTheme glassTheme;

  const FloatingCapsuleNavBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
    required this.glassTheme,
  });

  @override
  State<FloatingCapsuleNavBar> createState() => _FloatingCapsuleNavBarState();
}

class _FloatingCapsuleNavBarState extends State<FloatingCapsuleNavBar> {
  double? _pointerX;
  bool _isInteracting = false;

  static const double _indicatorSize = 6.0;
  static const double _horizontalEdgeInset = 20.0;

  void _updatePointer(double localX, double maxWidth) {
    final clamped = localX.clamp(
      _horizontalEdgeInset,
      (maxWidth - _horizontalEdgeInset).clamp(
        _horizontalEdgeInset,
        double.infinity,
      ),
    );
    setState(() {
      _isInteracting = true;
      _pointerX = clamped;
    });
  }

  void _endPointer() {
    if (!_isInteracting && _pointerX == null) return;
    setState(() {
      _isInteracting = false;
      _pointerX = null;
    });
  }

  double _settledCenterX({
    required double maxWidth,
    required int count,
    required int selectedIndex,
    required bool isRtl,
  }) {
    if (count <= 0) return maxWidth / 2;
    final visualIndex = isRtl ? (count - 1 - selectedIndex) : selectedIndex;
    final slotWidth = maxWidth / count;
    return (visualIndex + 0.5) * slotWidth;
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == TextDirection.rtl;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final count = widget.destinations.length;

    final navBar = NavigationBar(
      selectedIndex: widget.selectedIndex,
      backgroundColor: Colors.transparent,
      indicatorColor: AppColors.neonLime,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: 68,
      onDestinationSelected: widget.onDestinationSelected,
      destinations: widget.destinations,
    );

    final capsuleBody = DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.glassSurfaceElevated,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: widget.glassTheme.glassHighlightBorder),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: AppColors.glassShadow,
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
          final targetCenterX =
              _pointerX ??
              _settledCenterX(
                maxWidth: width,
                count: count,
                selectedIndex: widget.selectedIndex,
                isRtl: isRtl,
              );
          final indicatorLeft = (targetCenterX - (_indicatorSize / 2)).clamp(
            _horizontalEdgeInset,
            (width - _horizontalEdgeInset - _indicatorSize).clamp(
              _horizontalEdgeInset,
              double.infinity,
            ),
          );

          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) =>
                _updatePointer(event.localPosition.dx, width),
            onPointerMove: (event) =>
                _updatePointer(event.localPosition.dx, width),
            onPointerUp: (_) => _endPointer(),
            onPointerCancel: (_) => _endPointer(),
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                navBar,
                AnimatedPositioned(
                  key: const ValueKey<String>('capsuleInteractionIndicator'),
                  duration: (_isInteracting || disableAnimations)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: indicatorLeft,
                  bottom: 4,
                  child: IgnorePointer(
                    child: AnimatedContainer(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      width: _isInteracting
                          ? _indicatorSize + 2
                          : _indicatorSize,
                      height: _isInteracting
                          ? _indicatorSize + 2
                          : _indicatorSize,
                      decoration: BoxDecoration(
                        color: AppColors.neonLime,
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: AppColors.neonLime.withValues(alpha: 0.65),
                            blurRadius: _isInteracting ? 8 : 4,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: capsuleBody,
        ),
      ),
    );
  }
}
