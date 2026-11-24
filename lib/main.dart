import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/app_initializer.dart';
import 'app/backend_mode.dart';
import 'app/providers/banking_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppBackendConfig.fromEnvironment();
  final bootstrap = await AppInitializer.initialize(config: config);
  runApp(
    ProviderScope(
      overrides: [
        backendModeProvider.overrideWithValue(bootstrap.mode),
        if (bootstrap.mockApi != null)
          mockBankingApiProvider.overrideWithValue(bootstrap.mockApi!),
      ],
      child: const NovaBankApp(),
    ),
  );
}
