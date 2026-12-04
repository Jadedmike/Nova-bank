import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/banking_providers.dart';
import '../../../app/providers/dashboard_providers.dart';
import '../../../app/router/app_routes.dart';
import '../../../app/router/auth_navigation_notifier.dart';
import '../../../core/domain/entities/registration_result.dart';
import '../../../core/errors/banking_failure.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/validators.dart';
import '../../../l10n/l10n.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/locale_selector_chips.dart';
import '../../widgets/primary_button.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  late final TextEditingController _emailController;
  late final TextEditingController _passwordController;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _emailError;
  String? _passwordError;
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

  Future<void> _onCreateAccountPressed() async {
    if (_isSubmitting) return;

    final l10n = context.l10n;
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (Validators.validateEmail(email) != null) {
      setState(() {
        _emailError = BankingFailureMessageMapper.forRegister(
          ValidationFailure(
            field: 'email',
            code: email.isEmpty ? 'empty' : 'invalid',
          ),
          l10n: l10n,
        );
        _passwordError = null;
        _formError = null;
      });
      return;
    }

    if (Validators.validatePassword(password) != null) {
      setState(() {
        _emailError = null;
        _passwordError = BankingFailureMessageMapper.forRegister(
          ValidationFailure(
            field: 'password',
            code: password.isEmpty ? 'empty' : 'too_short',
          ),
          l10n: l10n,
        );
        _formError = null;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _emailError = null;
      _passwordError = null;
      _formError = null;
    });

    try {
      final result = await ref
          .read(authRepositoryProvider)
          .register(email: email, password: password);

      if (!mounted) return;

      switch (result) {
        case Success<RegistrationResult>(:final value):
          switch (value) {
            case RegistrationAuthenticated():
              if (ref.read(authNavigationProvider) !=
                  AuthNavigationStatus.authenticated) {
                ref.read(authSessionEpochProvider.notifier).bump();
                ref.read(authNavigationProvider.notifier).markAuthenticated();
              }
            case RegistrationConfirmationRequired(:final email):
              _showMessage(
                context.l10n.registrationConfirmationRequired(email),
              );
          }
        case Failure<RegistrationResult>(:final failure):
          setState(() {
            _formError = BankingFailureMessageMapper.forRegister(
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: <Widget>[
                          Text(
                            l10n.registerSubtitle,
                            style: AppTextStyles.bodySecondary,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 20),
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
                                Text(
                                  l10n.register,
                                  style: AppTextStyles.screenTitle,
                                ),
                                const SizedBox(height: 24),
                                CustomTextField(
                                  controller: _emailController,
                                  hintText: l10n.emailHint,
                                  enabled: !_isSubmitting,
                                  fillColor: AppColors.background,
                                  keyboardType: TextInputType.emailAddress,
                                  errorText: _emailError,
                                  onChanged: (_) {
                                    if (_emailError != null ||
                                        _formError != null) {
                                      setState(() {
                                        _emailError = null;
                                        _formError = null;
                                      });
                                    }
                                  },
                                  prefixIcon: const Icon(
                                    Icons.email_outlined,
                                    color: AppColors.textSecondary,
                                  ),
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const <String>[
                                    AutofillHints.email,
                                  ],
                                ),
                                const SizedBox(height: 16),
                                CustomTextField(
                                  controller: _passwordController,
                                  hintText: l10n.passwordHint,
                                  obscureText: _obscurePassword,
                                  enabled: !_isSubmitting,
                                  fillColor: AppColors.background,
                                  errorText: _passwordError,
                                  onChanged: (_) {
                                    if (_passwordError != null ||
                                        _formError != null) {
                                      setState(() {
                                        _passwordError = null;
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
                                    AutofillHints.newPassword,
                                  ],
                                  onSubmitted: (_) => _onCreateAccountPressed(),
                                ),
                                if (_formError != null) ...<Widget>[
                                  const SizedBox(height: 12),
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      _formError!,
                                      style: AppTextStyles.bodySecondary
                                          .copyWith(color: AppColors.danger),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 24),
                                PrimaryButton(
                                  text: l10n.createAccount,
                                  isLoading: _isSubmitting,
                                  onPressed: _onCreateAccountPressed,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextButton(
                            onPressed: _isSubmitting
                                ? null
                                : () {
                                    context.goNamed(AppRoutes.loginName);
                                  },
                            child: Text.rich(
                              TextSpan(
                                text: l10n.alreadyHaveAccountPrompt,
                                style: AppTextStyles.bodySecondary,
                                children: <InlineSpan>[
                                  TextSpan(
                                    text: l10n.login,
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
            ],
          ),
        ),
      ),
    );
  }
}
