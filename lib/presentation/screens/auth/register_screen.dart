import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/banking_providers.dart';
import '../../../app/providers/dashboard_providers.dart';
import '../../../core/domain/entities/registration_result.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/validators.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/custom_text_field.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/primary_button.dart';
import '../home/dashboard_screen.dart';
import 'login_screen.dart';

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

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final emailError = Validators.validateEmail(email);
    final passwordError = Validators.validatePassword(password);

    if (emailError != null) {
      _showMessage(emailError);
      return;
    }

    if (passwordError != null) {
      _showMessage(passwordError);
      return;
    }

    setState(() {
      _isSubmitting = true;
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
              ref.read(authSessionEpochProvider.notifier).bump();
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const DashboardScreen()),
              );
            case RegistrationConfirmationRequired(:final email):
              _showMessage(
                'Check $email to confirm your account before logging in.',
              );
          }
        case Failure<RegistrationResult>(:final failure):
          _showMessage(BankingFailureMessageMapper.forRegister(failure));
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
                      'Create your account',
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
                          Text('Register', style: AppTextStyles.screenTitle),
                          const SizedBox(height: 24),
                          CustomTextField(
                            controller: _emailController,
                            hintText: 'Email',
                            enabled: !_isSubmitting,
                            fillColor: AppColors.background,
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
                            hintText: 'Password',
                            obscureText: _obscurePassword,
                            enabled: !_isSubmitting,
                            fillColor: AppColors.background,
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
                                  ? 'Show password'
                                  : 'Hide password',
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
                          const SizedBox(height: 24),
                          PrimaryButton(
                            text: 'Create Account',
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
                              Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => const LoginScreen(),
                                ),
                              );
                            },
                      child: Text.rich(
                        TextSpan(
                          text: 'Already have an account? ',
                          style: AppTextStyles.bodySecondary,
                          children: <InlineSpan>[
                            TextSpan(
                              text: 'Login',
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
