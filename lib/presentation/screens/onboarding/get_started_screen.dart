import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/onboarding_provider.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/locale_selector_chips.dart';
import '../../widgets/nova_card_artwork.dart';
import '../../widgets/primary_button.dart';

/// First-launch onboarding screen introducing Nova Bank with dimensional card
/// artwork and a prominent Neon Lime Get Started call-to-action.
class GetStartedScreen extends ConsumerStatefulWidget {
  const GetStartedScreen({super.key});

  @override
  ConsumerState<GetStartedScreen> createState() => _GetStartedScreenState();
}

class _GetStartedScreenState extends ConsumerState<GetStartedScreen> {
  bool _isContinuing = false;

  Future<void> _onGetStartedPressed() async {
    if (_isContinuing) return;
    setState(() {
      _isContinuing = true;
    });
    try {
      await ref.read(onboardingProvider.notifier).completeOnboarding();
      if (!mounted) return;
      context.goNamed(AppRoutes.authChoiceName);
    } finally {
      if (mounted) {
        setState(() {
          _isContinuing = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: <Widget>[
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.glassHighlightBorder,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.account_balance_rounded,
                                  size: 20,
                                  color: AppColors.turquoise,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Flexible(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    'NOVA BANK',
                                    textDirection: TextDirection.ltr,
                                    style: AppTextStyles.cardTitle.copyWith(
                                      letterSpacing: 1.4,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const AppLocaleSelectorChips(compact: true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const NovaBankHeroCards(),
                          const SizedBox(height: 36),
                          Text(
                            l10n.getStartedHeadline,
                            style: AppTextStyles.display.copyWith(
                              fontSize: 30,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 28),
                          PrimaryButton(
                            text: l10n.getStartedButton,
                            isLoading: _isContinuing,
                            onPressed: _onGetStartedPressed,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
