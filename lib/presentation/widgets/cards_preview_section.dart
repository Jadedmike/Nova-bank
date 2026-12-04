import 'package:material_ui/material_ui.dart';

import '../../app/providers/card_providers.dart';
import '../../core/domain/entities/virtual_card.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';

/// Compact Virtual Cards preview displayed on the Home tab.
///
/// Always keeps card numbers masked, never exposes CVV, handles loading/empty/
/// error states gracefully, and navigates to the dedicated Cards tab via
/// [onViewAllCards].
class CardsPreviewSection extends StatelessWidget {
  final CardsState cardsState;
  final String? errorMessage;
  final VoidCallback onViewAllCards;
  final VoidCallback? onRetry;

  const CardsPreviewSection({
    super.key,
    required this.cardsState,
    required this.errorMessage,
    required this.onViewAllCards,
    required this.onRetry,
  });

  String _localizedStatus(AppLocalizations l10n, VirtualCardStatus status) {
    return switch (status) {
      VirtualCardStatus.active => l10n.cardStatusActive,
      VirtualCardStatus.frozen => l10n.cardStatusFrozen,
      VirtualCardStatus.closed => l10n.cardStatusClosed,
    };
  }

  Color _statusColor(VirtualCardStatus status) {
    return switch (status) {
      VirtualCardStatus.active => AppColors.neonLime,
      VirtualCardStatus.frozen => AppColors.turquoise,
      VirtualCardStatus.closed => AppColors.textMuted,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final previewCard =
        cardsState.defaultCard ??
        (cardsState.cards.isNotEmpty ? cardsState.cards.first : null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 2,
            children: <Widget>[
              Text(l10n.cardsPreviewTitle, style: AppTextStyles.sectionTitle),
              TextButton(
                key: const ValueKey<String>('homeCardsViewAllButton'),
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                ),
                onPressed: onViewAllCards,
                child: Text(l10n.viewAll),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        if (cardsState.isLoading && previewCard == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          )
        else if (errorMessage != null && previewCard == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.error_outline,
                  color: AppColors.danger,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    errorMessage!,
                    style: AppTextStyles.bodySecondary,
                  ),
                ),
                if (onRetry != null)
                  TextButton(onPressed: onRetry, child: Text(l10n.retry)),
              ],
            ),
          )
        else if (previewCard == null)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surfaceElevated,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: <Widget>[
                const Icon(
                  Icons.credit_card_outlined,
                  color: AppColors.textMuted,
                  size: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    l10n.noCardsYet,
                    style: AppTextStyles.bodySecondary,
                  ),
                ),
              ],
            ),
          )
        else
          InkWell(
            key: const ValueKey<String>('homeCardsPreviewTile'),
            onTap: onViewAllCards,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    AppColors.cardTealStart,
                    AppColors.cardDarkEnd,
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.glassHighlightBorder),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.credit_card_rounded,
                      color: AppColors.turquoise,
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          previewCard.showsCardholderName
                              ? previewCard.cardholderName!
                              : l10n.defaultVirtualCardLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${previewCard.maskedDisplayNumber}  •  ${previewCard.formattedExpiry}',
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.caption.copyWith(
                            color: AppColors.iceWhite.withValues(alpha: 0.8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: _statusColor(
                        previewCard.status,
                      ).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      _localizedStatus(l10n, previewCard.status),
                      style: AppTextStyles.caption.copyWith(
                        color: _statusColor(previewCard.status),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
