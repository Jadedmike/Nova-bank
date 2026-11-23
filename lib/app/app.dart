import 'package:material_ui/material_ui.dart';
import '../core/theme/app_theme.dart';
import '../presentation/screens/splash/splash_screen.dart';

class NovaBankApp extends StatelessWidget {
  const NovaBankApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Nova Bank',
      debugShowCheckedModeBanner: false,

      theme: AppTheme.darkTheme,

      home: const SplashScreen(),
    );
  }
}
