import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/banking_providers.dart';
import '../../../app/providers/dashboard_providers.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/router/auth_navigation_notifier.dart';
import '../../../core/domain/entities/user.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../l10n/l10n.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/locale_selector_chips.dart';
import '../../widgets/primary_button.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _formError;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController();
    _passwordController = TextEditingController();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onLoginPressed() async {
    if (_isSubmitting) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    setState(() {
      _isSubmitting = true;
      _formError = null;
    });

    try {
      final result = await ref
          .read(authRepositoryProvider)
          .login(email: email, password: password);

      if (!mounted) return;

      switch (result) {
        case Success<User>():
          if (ref.read(authNavigationProvider) !=
              AuthNavigationStatus.authenticated) {
            ref.read(authSessionEpochProvider.notifier).bump();
            ref.read(authNavigationProvider.notifier).markAuthenticated();
          }
        case Failure<User>(:final failure):
          setState(() {
            _formError = BankingFailureMessageMapper.forLogin(
              failure,
              l10n: context.l10n,
            );
          });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    const Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: AppLocaleSelectorChips(compact: true),
                    ),
                    const SizedBox(height: 12),
                    GlassContainer(
                      padding: const EdgeInsets.all(14),
                      borderRadius: BorderRadius.circular(18),
                      borderColor: glassTheme.glassHighlightBorder,
                      child: const Icon(
                        Icons.account_balance_rounded,
                        color: AppColors.primary,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Nova Bank',
                      style: AppTextStyles.appTitle,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.loginSubtitle,
                      style: AppTextStyles.bodySecondary,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    GlassContainer(
                      useBlur: true,
                      width: double.infinity,
                      padding: const EdgeInsets.all(24),
                      borderRadius: BorderRadius.circular(24),
                      borderColor: glassTheme.glassHighlightBorder,
                      boxShadow: const <BoxShadow>[
                        BoxShadow(
                          color: AppColors.glassShadow,
                          blurRadius: 24,
                          offset: Offset(0, 10),
                        ),
                      ],
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(l10n.login, style: AppTextStyles.screenTitle),
                          const SizedBox(height: 24),
                          CustomTextField(
                            controller: _emailController,
                            hintText: l10n.emailHint,
                            enabled: !_isSubmitting,
                            fillColor: AppColors.background,
                            keyboardType: TextInputType.emailAddress,
                            onChanged: (_) {
                              if (_formError != null) {
                                setState(() {
                                  _formError = null;
                                });
                              }
                            },
                            prefixIcon: const Icon(
                              Icons.email_outlined,
                              color: AppColors.textSecondary,
                            ),
                            textInputAction: TextInputAction.next,
                            autofillHints: const <String>[AutofillHints.email],
                          ),
                          const SizedBox(height: 16),
                          CustomTextField(
                            controller: _passwordController,
                            hintText: l10n.passwordHint,
                            obscureText: _obscurePassword,
                            enabled: !_isSubmitting,
                            fillColor: AppColors.background,
                            onChanged: (_) {
                              if (_formError != null) {
                                setState(() {
                                  _formError = null;
                                });
                              }
                            },
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                              color: AppColors.textSecondary,
                            ),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              tooltip: _obscurePassword
                                  ? l10n.showPassword
                                  : l10n.hidePassword,
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            textInputAction: TextInputAction.done,
                            autofillHints: const <String>[
                              AutofillHints.password,
                            ],
                            onSubmitted: (_) => _onLoginPressed(),
                          ),
                          if (_formError != null) ...<Widget>[
                            const SizedBox(height: 12),
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                _formError!,
                                style: AppTextStyles.bodySecondary.copyWith(
                                  color: AppColors.danger,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(height: 24),
                          PrimaryButton(
                            text: l10n.login,
                            isLoading: _isSubmitting,
                            onPressed: _onLoginPressed,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextButton(
                      onPressed: _isSubmitting
                          ? null
                          : () {
                              context.goNamed(AppRoutes.registerName);
                            },
                      child: Text.rich(
                        TextSpan(
                          text: l10n.dontHaveAccountPrompt,
                          style: AppTextStyles.bodySecondary,
                          children: <InlineSpan>[
                            TextSpan(
                              text: l10n.createAccount,
                              style: AppTextStyles.bodySecondary.copyWith(
                                color: AppColors.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
