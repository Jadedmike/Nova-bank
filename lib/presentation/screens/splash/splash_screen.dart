import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/providers/banking_providers.dart';
import '../../../core/domain/entities/user.dart';
import '../../../core/errors/result.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_glass_theme.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../utils/banking_failure_message_mapper.dart';
import '../../widgets/ambient_background.dart';
import '../../widgets/glass_container.dart';
import '../../widgets/primary_button.dart';
import '../auth/login_screen.dart';
import '../auth/register_screen.dart';
import '../home/dashboard_screen.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  String? _errorMessage;
  bool _isChecking = false;
  bool _hasNavigated = false;

  @override
  void initState() {
    super.initState();

    Future.delayed(const Duration(seconds: 2), _navigateAfterSplash);
  }

  Future<void> _navigateAfterSplash() async {
    if (!mounted || _isChecking || _hasNavigated) return;

    setState(() {
      _isChecking = true;
    });

    try {
      final authRepository = ref.read(authRepositoryProvider);

      final currentUserResult = await authRepository.getCurrentUser();
      if (!mounted || _hasNavigated) return;

      switch (currentUserResult) {
        case Failure<User?>(:final failure):
          setState(() {
            _errorMessage = BankingFailureMessageMapper.forSplash(failure);
          });
          return;
        case Success<User?>(value: final currentUser):
          if (currentUser != null) {
            _hasNavigated = true;
            Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => const DashboardScreen()),
            );
            return;
          }
      }

      final hasUsersResult = await authRepository.hasRegisteredUsers();
      if (!mounted || _hasNavigated) return;

      switch (hasUsersResult) {
        case Failure<bool>(:final failure):
          setState(() {
            _errorMessage = BankingFailureMessageMapper.forSplash(failure);
          });
          return;
        case Success<bool>(value: final hasUser):
          _hasNavigated = true;
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) =>
                  hasUser ? const LoginScreen() : const RegisterScreen(),
            ),
          );
      }
    } finally {
      if (mounted && !_hasNavigated) {
        setState(() {
          _isChecking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorMessage = _errorMessage;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: AmbientBackground(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    GlassContainer(
                      padding: const EdgeInsets.all(16),
                      borderRadius: BorderRadius.circular(20),
                      borderColor: glassTheme.glassHighlightBorder,
                      child: const Icon(
                        Icons.account_balance_rounded,
                        color: AppColors.primary,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Nova Bank',
                      style: AppTextStyles.appTitle,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    if (errorMessage == null) ...<Widget>[
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Checking session...',
                        style: AppTextStyles.bodySecondary,
                        textAlign: TextAlign.center,
                      ),
                    ] else
                      GlassContainer(
                        useBlur: true,
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        borderRadius: BorderRadius.circular(20),
                        borderColor: glassTheme.glassHighlightBorder,
                        boxShadow: const <BoxShadow>[
                          BoxShadow(
                            color: AppColors.glassShadow,
                            blurRadius: 24,
                            offset: Offset(0, 10),
                          ),
                        ],
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            const Icon(
                              Icons.error_outline,
                              color: AppColors.danger,
                              size: 28,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              errorMessage,
                              style: AppTextStyles.bodySecondary.copyWith(
                                color: AppColors.textPrimary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 20),
                            PrimaryButton(
                              text: 'Retry',
                              isLoading: _isChecking,
                              onPressed: _isChecking
                                  ? null
                                  : _navigateAfterSplash,
                            ),
                          ],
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
