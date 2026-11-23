import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/app_initializer.dart';
import 'app/providers/banking_providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = await AppInitializer.init();
  runApp(
    ProviderScope(
      overrides: [mockBankingApiProvider.overrideWithValue(api)],
      child: const NovaBankApp(),
    ),
  );
}
