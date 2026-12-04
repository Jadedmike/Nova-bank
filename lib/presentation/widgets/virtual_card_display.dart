import 'package:material_ui/material_ui.dart';

import '../../core/domain/entities/virtual_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';
import 'nova_card_artwork.dart';

enum _VirtualCardMenuAction { toggleFreeze, toggleDetails }

/// Visually prominent demonstrative virtual bank card widget.
///
/// Enforces Nova Bank Virtual Cards presentation rules:
/// - Default cards NEVER display a cardholder name.
/// - Custom cards display the user-entered cardholder name.
/// - Card number and display-only demo CVV are masked unless [showDetails]
///   is explicitly enabled by the user.
/// - Status indicator reflects [VirtualCard.status] directly from provider
///   state (green for active, red for frozen, muted for closed).
/// - Integrated bottom-left vertical three-dot menu exposes Freeze/Unfreeze
///   (non-closed cards only) and Show/Hide Card Details actions.
class VirtualCardDisplay extends StatelessWidget {
  final VirtualCard card;
  final bool showDetails;
  final bool isUpdating;
  final VoidCallback? onToggleDetails;
  final VoidCallback? onToggleFreeze;

  const VirtualCardDisplay({
    super.key,
    required this.card,
    required this.showDetails,
    this.isUpdating = false,
    this.onToggleDetails,
    this.onToggleFreeze,
  });

  String _localizedStatus(AppLocalizations l10n) {
    return switch (card.status) {
      VirtualCardStatus.active => l10n.cardStatusActive,
      VirtualCardStatus.frozen => l10n.cardStatusFrozen,
      VirtualCardStatus.closed => l10n.cardStatusClosed,
    };
  }

  Color _statusIndicatorColor() {
    return switch (card.status) {
      VirtualCardStatus.active => AppColors.success,
      VirtualCardStatus.frozen => AppColors.danger,
      VirtualCardStatus.closed => AppColors.textMuted,
    };
  }

  LinearGradient _cardGradient() {
    if (card.status == VirtualCardStatus.closed) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF1A222D), Color(0xFF11161E)],
      );
    }
    if (card.status == VirtualCardStatus.frozen) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[Color(0xFF133342), Color(0xFF0E2230)],
      );
    }
    if (card.kind == VirtualCardKind.defaultCard) {
      return const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: <Color>[
          AppColors.cardTealStart,
          AppColors.cardTealMid,
          AppColors.cardTealEnd,
        ],
      );
    }
    return const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[AppColors.cardDarkStart, AppColors.cardDarkEnd],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final statusColor = _statusIndicatorColor();
    final isClosed = card.status == VirtualCardStatus.closed;
    final isFrozen = card.status == VirtualCardStatus.frozen;
    final displayedNumber = showDetails
        ? card.displayNumber
        : card.maskedDisplayNumber;
    final displayedCvv = showDetails ? card.demoCvv : '•••';
    final showMenu =
        onToggleDetails != null || (!isClosed && onToggleFreeze != null);
    final ambientDirection = Directionality.of(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: AspectRatio(
        aspectRatio: 1.586,
        child: Container(
          decoration: BoxDecoration(
            gradient: _cardGradient(),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isFrozen
                  ? AppColors.danger.withValues(alpha: 0.55)
                  : AppColors.glassHighlightBorder,
              width: 1.2,
            ),
            boxShadow: const <BoxShadow>[
              BoxShadow(
                color: AppColors.glassShadow,
                blurRadius: 28,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(23),
            child: Stack(
              children: <Widget>[
                Positioned.fill(
                  child: CustomPaint(
                    painter: NovaCardPatternPainter(
                      primaryLineColor: card.kind == VirtualCardKind.defaultCard
                          ? const Color(0x3DF4F8FB)
                          : const Color(0x2E35CFC1),
                      secondaryGlowColor: statusColor.withValues(alpha: 0.18),
                      seedOffset: card.kind == VirtualCardKind.defaultCard
                          ? 0.4
                          : -0.6,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        // Top Row: NOVA BANK brand + status indicator dot beside it
                        Row(
                          textDirection: TextDirection.ltr,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Flexible(
                              child: Text(
                                'NOVA BANK',
                                textDirection: TextDirection.ltr,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.iceWhite,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Semantics(
                              label: l10n.cardStatusSemanticLabel(
                                _localizedStatus(l10n),
                              ),
                              child: Container(
                                key: const ValueKey<String>(
                                  'virtualCardStatusIndicator',
                                ),
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                  boxShadow: <BoxShadow>[
                                    BoxShadow(
                                      color: statusColor.withValues(
                                        alpha: 0.55,
                                      ),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Middle Row: Synthetic Demo Card Number
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            displayedNumber,
                            key: const ValueKey<String>(
                              'virtualCardDisplayNumber',
                            ),
                            textDirection: TextDirection.ltr,
                            style: AppTextStyles.screenTitle.copyWith(
                              color: AppColors.iceWhite,
                              letterSpacing: 1.6,
                              fontFeatures: const <FontFeature>[
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),

                        // Bottom Row: Bottom-left 3-dot menu + Optional Cardholder Name + Expiry & Demo CVV
                        Row(
                          textDirection: TextDirection.ltr,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: <Widget>[
                            if (showMenu)
                              SizedBox(
                                width: 32,
                                height: 32,
                                child: PopupMenuButton<_VirtualCardMenuAction>(
                                  key: const ValueKey<String>(
                                    'virtualCardMenuButton',
                                  ),
                                  tooltip: l10n.cardActionsMenuTooltip,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 204,
                                  ),
                                  color: AppColors.surfaceElevated,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    side: const BorderSide(
                                      color: AppColors.border,
                                    ),
                                  ),
                                  icon: isUpdating
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: AppColors.iceWhite,
                                          ),
                                        )
                                      : Icon(
                                          Icons.more_vert_rounded,
                                          color: AppColors.iceWhite.withValues(
                                            alpha: 0.9,
                                          ),
                                          size: 20,
                                        ),
                                  onSelected: (action) {
                                    switch (action) {
                                      case _VirtualCardMenuAction.toggleFreeze:
                                        if (!isUpdating && !isClosed) {
                                          onToggleFreeze?.call();
                                        }
                                      case _VirtualCardMenuAction.toggleDetails:
                                        onToggleDetails?.call();
                                    }
                                  },
                                  itemBuilder: (menuContext) {
                                    final menuL10n = menuContext.l10n;
                                    return <
                                      PopupMenuEntry<_VirtualCardMenuAction>
                                    >[
                                      if (!isClosed && onToggleFreeze != null)
                                        PopupMenuItem<_VirtualCardMenuAction>(
                                          key: const ValueKey<String>(
                                            'cardMenuFreezeItem',
                                          ),
                                          value: _VirtualCardMenuAction
                                              .toggleFreeze,
                                          enabled: !isUpdating,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                isFrozen
                                                    ? Icons.lock_open_rounded
                                                    : Icons.ac_unit_rounded,
                                                size: 18,
                                                color: isFrozen
                                                    ? AppColors.success
                                                    : AppColors.danger,
                                              ),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: Text(
                                                  isFrozen
                                                      ? menuL10n.unfreezeCard
                                                      : menuL10n.freezeCard,
                                                  style: AppTextStyles.body,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (onToggleDetails != null)
                                        PopupMenuItem<_VirtualCardMenuAction>(
                                          key: const ValueKey<String>(
                                            'cardMenuDetailsItem',
                                          ),
                                          value: _VirtualCardMenuAction
                                              .toggleDetails,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Icon(
                                                showDetails
                                                    ? Icons
                                                          .visibility_off_outlined
                                                    : Icons.visibility_outlined,
                                                size: 18,
                                                color: AppColors.iceWhite,
                                              ),
                                              const SizedBox(width: 10),
                                              Flexible(
                                                child: Text(
                                                  showDetails
                                                      ? menuL10n.hideCardDetails
                                                      : menuL10n
                                                            .showCardDetails,
                                                  style: AppTextStyles.body,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                    ];
                                  },
                                ),
                              ),
                            if (card.showsCardholderName)
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Directionality(
                                    textDirection: ambientDirection,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Text(
                                          l10n.cardholderNameLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.caption.copyWith(
                                            color: AppColors.iceWhite
                                                .withValues(alpha: 0.7),
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          card.cardholderName!,
                                          key: const ValueKey<String>(
                                            'virtualCardHolderName',
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTextStyles.cardTitle
                                              .copyWith(
                                                color: AppColors.iceWhite,
                                                fontSize: 15,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            else
                              const Spacer(),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.bottomRight,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: <Widget>[
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Text(
                                          l10n.expiryLabel,
                                          style: AppTextStyles.caption.copyWith(
                                            color: AppColors.iceWhite
                                                .withValues(alpha: 0.7),
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          card.formattedExpiry,
                                          textDirection: TextDirection.ltr,
                                          style: AppTextStyles.body.copyWith(
                                            color: AppColors.iceWhite,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 14),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: <Widget>[
                                        Text(
                                          l10n.demoCvvLabel,
                                          style: AppTextStyles.caption.copyWith(
                                            color: AppColors.iceWhite
                                                .withValues(alpha: 0.7),
                                            fontSize: 11,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          displayedCvv,
                                          key: const ValueKey<String>(
                                            'virtualCardDemoCvv',
                                          ),
                                          textDirection: TextDirection.ltr,
                                          style: AppTextStyles.body.copyWith(
                                            color: AppColors.iceWhite,
                                            fontWeight: FontWeight.w600,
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
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
