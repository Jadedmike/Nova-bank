import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../auth/register_screen.dart';
import '../auth/login_screen.dart';
import '../../../data/services/auth_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();

    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;

      final hasUser = AuthService.hasUser();

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) =>
              hasUser ? const LoginScreen() : const RegisterScreen(),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(child: Text('Nova Bank', style: AppTextStyles.appTitle)),
    );
  }
}
