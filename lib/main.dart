import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/app_initializer.dart';
import 'app/backend_mode.dart';
import 'app/providers/banking_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final config = AppBackendConfig.fromEnvironment();
    final bootstrap = await AppInitializer.initialize(config: config);
    runApp(
      ProviderScope(
        overrides: [
          backendModeProvider.overrideWithValue(bootstrap.mode),
          if (bootstrap.mockApi != null)
            mockBankingApiProvider.overrideWithValue(bootstrap.mockApi!),
          if (bootstrap.supabaseClient != null)
            supabaseClientProvider.overrideWithValue(bootstrap.supabaseClient!),
        ],
        child: const NovaBankApp(),
      ),
    );
  } catch (error) {
    runApp(StartupErrorApp(message: _formatStartupError(error)));
  }
}

String _formatStartupError(Object error) {
  if (error is ArgumentError || error is StateError) {
    return error.toString();
  }
  return 'Unable to initialize the configured backend. '
      'Please verify your startup configuration and network connectivity.';
}

/// Minimal startup fallback UI shown when backend configuration or
/// initialization fails explicitly before [NovaBankApp] can boot.
class StartupErrorApp extends StatelessWidget {
  final String message;

  const StartupErrorApp({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.error_outline_rounded, size: 48),
                  const SizedBox(height: 16),
                  const Text(
                    'Startup Error',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(message, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
