import 'package:material_ui/material_ui.dart';

import '../../../app/providers/card_providers.dart';
import '../../../core/domain/entities/virtual_card.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../layout/breakpoints.dart';
import '../../layout/responsive_content.dart';
import '../../widgets/dashboard_tab_header.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/virtual_card_display.dart';

/// Dedicated Cards tab displaying the user's virtual cards inside a
/// horizontally swipeable [PageView] carousel with an integrated bottom-left
/// actions menu per card, conditional "Your Cards" header when custom cards
/// exist, and the Create a New Card entry point directly below the carousel.
class CardsTabView extends StatefulWidget {
  final CardsState cardsState;
  final bool hasActiveAccounts;
  final bool isVisible;
  final String? errorMessage;
  final bool isRefreshing;
  final bool showHeaderLogout;
  final RefreshCallback onRefresh;
  final VoidCallback? onDesktopRefresh;
  final VoidCallback? onRetry;
  final VoidCallback onLogout;
  final VoidCallback onCreateCard;
  final ValueChanged<VirtualCard> onToggleFreeze;

  const CardsTabView({
    super.key,
    required this.cardsState,
    required this.hasActiveAccounts,
    required this.isVisible,
    required this.errorMessage,
    required this.isRefreshing,
    required this.showHeaderLogout,
    required this.onRefresh,
    required this.onDesktopRefresh,
    required this.onRetry,
    required this.onLogout,
    required this.onCreateCard,
    required this.onToggleFreeze,
  });

  @override
  State<CardsTabView> createState() => _CardsTabViewState();
}

class _CardsTabViewState extends State<CardsTabView> {
  PageController? _pageController;
  bool _isDisposed = false;
  String? _selectedCardId;
  int _currentIndex = 0;
  bool _isDetailsRevealed = false;

  static const double _cardAspectRatio = 1.586;
  static const double _maxCardWidth = 420.0;
  static const double _carouselShadowBuffer = 16.0;

  PageController _ensurePageController() {
    assert(!_isDisposed, 'PageController must not be accessed after dispose.');
    return _pageController ??= PageController(initialPage: _currentIndex);
  }

  List<VirtualCard> _orderedCards(CardsState state) {
    final cards = state.cards;
    if (cards.isEmpty) return const <VirtualCard>[];
    final defaultCard = state.defaultCard;
    if (defaultCard == null) return cards;
    return <VirtualCard>[
      defaultCard,
      ...cards.where((card) => card.id != defaultCard.id),
    ];
  }

  @override
  void initState() {
    super.initState();
    final initialCards = _orderedCards(widget.cardsState);
    if (initialCards.isNotEmpty) {
      _selectedCardId = initialCards.first.id;
      _currentIndex = 0;
    }
    _ensurePageController();
  }

  @override
  void dispose() {
    _isDisposed = true;
    final controller = _pageController;
    _pageController = null;
    controller?.dispose();
    super.dispose();
  }

  void _schedulePageSync(int targetIndex, {bool animate = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = _pageController;
      if (!mounted ||
          _isDisposed ||
          controller == null ||
          controller.positions.length != 1) {
        return;
      }
      final cards = _orderedCards(widget.cardsState);
      if (cards.isEmpty) return;
      final clamped = targetIndex.clamp(0, cards.length - 1);
      final currentPage = controller.position.haveDimensions
          ? controller.page?.round()
          : null;
      if (currentPage == clamped) return;
      final disableAnimations = MediaQuery.disableAnimationsOf(context);
      if (animate && !disableAnimations) {
        controller.animateToPage(
          clamped,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        controller.jumpToPage(clamped);
      }
    });
  }

  @override
  void didUpdateWidget(covariant CardsTabView oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Reset revealed details whenever leaving the Cards tab.
    if (oldWidget.isVisible && !widget.isVisible && _isDetailsRevealed) {
      _isDetailsRevealed = false;
    }

    final oldCards = _orderedCards(oldWidget.cardsState);
    final newCards = _orderedCards(widget.cardsState);

    if (newCards.isEmpty) {
      _selectedCardId = null;
      _currentIndex = 0;
      _isDetailsRevealed = false;
      return;
    }

    // If a new custom card was just created, select and scroll to it.
    if (oldCards.isNotEmpty && newCards.length > oldCards.length) {
      final oldIds = oldCards.map((c) => c.id).toSet();
      final newlyAddedIndex = newCards.indexWhere(
        (card) => !oldIds.contains(card.id),
      );
      if (newlyAddedIndex >= 0) {
        _selectedCardId = newCards[newlyAddedIndex].id;
        _currentIndex = newlyAddedIndex;
        _isDetailsRevealed = false;
        _schedulePageSync(newlyAddedIndex, animate: true);
        return;
      }
    }

    // Keep the currently selected card stable across refreshes if it still exists.
    if (_selectedCardId != null) {
      final existingIndex = newCards.indexWhere(
        (card) => card.id == _selectedCardId,
      );
      if (existingIndex >= 0) {
        if (_currentIndex != existingIndex) {
          _currentIndex = existingIndex;
          _schedulePageSync(existingIndex);
        }
        return;
      }
    }

    // Fallback safely to the default card (index 0) or first available card.
    _selectedCardId = newCards.first.id;
    _currentIndex = 0;
    _isDetailsRevealed = false;
    _schedulePageSync(0);
  }

  void _onPageChanged(int index, List<VirtualCard> cards) {
    if (index < 0 || index >= cards.length) return;
    final nextCard = cards[index];
    if (_currentIndex == index && _selectedCardId == nextCard.id) return;
    setState(() {
      _currentIndex = index;
      _selectedCardId = nextCard.id;
      _isDetailsRevealed = false;
    });
  }

  Widget _buildPageIndicator({
    required AppLocalizations l10n,
    required int currentIndex,
    required int totalCount,
    required bool disableAnimations,
  }) {
    final semanticLabel = l10n.cardCarouselPositionSemantic(
      currentIndex + 1,
      totalCount,
    );

    return Semantics(
      label: semanticLabel,
      liveRegion: true,
      child: Column(
        key: const ValueKey<String>('cardCarouselPageIndicator'),
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List<Widget>.generate(totalCount, (index) {
              final isActive = index == currentIndex;
              return AnimatedContainer(
                duration: disableAnimations
                    ? Duration.zero
                    : const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.symmetric(horizontal: 4),
                width: isActive ? 20 : 7,
                height: 7,
                decoration: BoxDecoration(
                  color: isActive ? AppColors.neonLime : AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          Text(
            '${currentIndex + 1} / $totalCount',
            key: const ValueKey<String>('cardCarouselPositionText'),
            textDirection: TextDirection.ltr,
            style: AppTextStyles.caption.copyWith(
              color: AppColors.textSecondary,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required AppLocalizations l10n,
    required double contentWidth,
  }) {
    final state = widget.cardsState;

    if (state.isLoading && state.cards.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (widget.errorMessage != null && state.cards.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.error_outline,
                size: 32,
                color: AppColors.danger,
              ),
              const SizedBox(height: 12),
              Text(
                widget.errorMessage!,
                style: AppTextStyles.bodySecondary.copyWith(
                  color: AppColors.textPrimary,
                ),
                textAlign: TextAlign.center,
              ),
              if (widget.onRetry != null) ...<Widget>[
                const SizedBox(height: 14),
                TextButton.icon(
                  onPressed: widget.onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(l10n.retry),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final cards = _orderedCards(state);
    if (cards.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surfaceElevated,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border),
                ),
                child: const Icon(
                  Icons.credit_card_outlined,
                  size: 32,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                l10n.noCardsYet,
                style: AppTextStyles.cardTitle,
                textAlign: TextAlign.center,
              ),
              if (!widget.hasActiveAccounts) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  l10n.noActiveAccountForCard,
                  style: AppTextStyles.bodySecondary,
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: PrimaryButton(
                  key: const ValueKey<String>('createNewCardButton'),
                  text: l10n.createNewCard,
                  onPressed: widget.hasActiveAccounts
                      ? widget.onCreateCard
                      : null,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final safeIndex = _currentIndex.clamp(0, cards.length - 1);
    final controller = _ensurePageController();
    final hasCustomCards = state.customCards.isNotEmpty;
    final canCreate = state.canCreateCustomCard && widget.hasActiveAccounts;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final effectiveCardWidth = contentWidth.clamp(0.0, _maxCardWidth);
    final carouselHeight =
        (effectiveCardWidth / _cardAspectRatio) + _carouselShadowBuffer;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        // Conditional "Your Cards" header + counter (shown once above the carousel
        // only when one or more custom cards exist)
        if (hasCustomCards) ...<Widget>[
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 4,
              children: <Widget>[
                Text(
                  l10n.selectCardLabel,
                  key: const ValueKey<String>('yourCardsHeading'),
                  style: AppTextStyles.sectionTitle,
                ),
                Text(
                  l10n.cardCountSummary(state.nonClosedCustomCardCount),
                  key: const ValueKey<String>('customCardCounter'),
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Horizontally swipeable card carousel with bounded height
        SizedBox(
          height: carouselHeight,
          child: PageView.builder(
            key: const ValueKey<String>('virtualCardsCarousel'),
            controller: controller,
            itemCount: cards.length,
            physics: cards.length > 1
                ? const PageScrollPhysics()
                : const NeverScrollableScrollPhysics(),
            onPageChanged: (index) => _onPageChanged(index, cards),
            itemBuilder: (pageContext, index) {
              final card = cards[index];
              final isCurrentPage = index == safeIndex;
              final isUpdating = state.isUpdatingCard(card.id);
              final isClosed = card.status == VirtualCardStatus.closed;

              final cardWidget = Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Center(
                  child: Semantics(
                    container: true,
                    selected: isCurrentPage,
                    label: l10n.cardCarouselPositionSemantic(
                      index + 1,
                      cards.length,
                    ),
                    child: VirtualCardDisplay(
                      key: ValueKey<String>('virtualCard_${card.id}'),
                      card: card,
                      showDetails: isCurrentPage && _isDetailsRevealed,
                      isUpdating: isUpdating,
                      onToggleDetails: () {
                        if (!isCurrentPage) return;
                        setState(() {
                          _isDetailsRevealed = !_isDetailsRevealed;
                        });
                      },
                      onToggleFreeze: isClosed
                          ? null
                          : () => widget.onToggleFreeze(card),
                    ),
                  ),
                ),
              );

              if (disableAnimations || cards.length <= 1) {
                return cardWidget;
              }

              return AnimatedBuilder(
                animation: controller,
                child: cardWidget,
                builder: (context, child) {
                  double pageOffset = 0.0;
                  if (controller.positions.length == 1 &&
                      controller.position.haveDimensions) {
                    pageOffset =
                        (controller.page ?? safeIndex.toDouble()) - index;
                  } else {
                    pageOffset = (safeIndex - index).toDouble();
                  }
                  final distance = pageOffset.abs().clamp(0.0, 1.0);
                  final scale = 1.0 - (distance * 0.05);
                  final opacity = 1.0 - (distance * 0.18);
                  return Opacity(
                    opacity: opacity,
                    child: Transform.scale(scale: scale, child: child),
                  );
                },
              );
            },
          ),
        ),

        if (cards.length > 1) ...<Widget>[
          const SizedBox(height: 12),
          _buildPageIndicator(
            l10n: l10n,
            currentIndex: safeIndex,
            totalCount: cards.length,
            disableAnimations: disableAnimations,
          ),
        ],

        const SizedBox(height: 24),

        // Create a New Card CTA directly below the carousel
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxCardWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PrimaryButton(
                  key: const ValueKey<String>('createNewCardButton'),
                  text: l10n.createNewCard,
                  isLoading: state.isCreating,
                  onPressed: canCreate ? widget.onCreateCard : null,
                ),
                if (!widget.hasActiveAccounts) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    l10n.noActiveAccountForCard,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.danger,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ] else if (!state.canCreateCustomCard) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    l10n.maxCustomCardsReached,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sizeClass = ResponsiveBreakpoints.of(context);

    return SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = ResponsiveContentLayout.horizontalPadding(
            availableWidth: constraints.maxWidth,
            sizeClass: sizeClass,
          );
          final contentWidth = (constraints.maxWidth - (horizontalPadding * 2))
              .clamp(0.0, double.infinity);

          return RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: <Widget>[
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    28,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        DashboardTabHeader(
                          title: l10n.cardsTitle,
                          subtitle: l10n.cardsSubtitle,
                          onLogout: widget.onLogout,
                          onRefresh: sizeClass.showsDesktopRefreshButton
                              ? widget.onDesktopRefresh
                              : null,
                          isRefreshing: widget.isRefreshing,
                          isRefreshDisabled: widget.cardsState.isLoading,
                          showLogout: widget.showHeaderLogout,
                        ),
                        const SizedBox(height: 24),
                        _buildBody(
                          context: context,
                          l10n: l10n,
                          contentWidth: contentWidth,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
