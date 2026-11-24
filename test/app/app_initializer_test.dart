import 'dart:io';

import 'package:bank_systm/app/app_initializer.dart';
import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/core/constants/app_constants.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/remote/supabase/supabase_config.dart';
import 'package:bank_systm/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    await Hive.close();
    tempDir = await Directory.systemTemp.createTemp(
      'nova_bank_app_initializer_test_',
    );
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AppInitializer.init', () {
    test(
      'opens typed mock state box, seeds approved USD configuration, and returns an initialized MockBankingApi',
      () async {
        final api = await AppInitializer.init(initFlutterHive: false);

        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isTrue);

        final stateBox = Hive.box<Map>(AppConstants.mockBankStateBox);
        expect(stateBox.containsKey(MockBankStore.stateKey), isTrue);

        final rawState = stateBox.get(MockBankStore.stateKey)!;
        final accounts = rawState['accounts'] as Map;
        final demoAccount = accounts['NB-100001'] as Map;
        expect(demoAccount['id'], 'NB-100001');
        expect(demoAccount['currencyCode'], 'USD');
        expect(demoAccount['balanceMinorUnits'], 100000);
        expect(demoAccount['fractionalDigits'], 2);

        // Verify returned API is initialized and ready for use via Riverpod providers.
        final container = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        final authRepo = container.read(authRepositoryProvider);
        final accountRepo = container.read(accountRepositoryProvider);

        expect(await authRepo.hasRegisteredUsers(), const Success<bool>(false));

        final registerResult = await authRepo.register(
          email: 'alice@example.com',
          username: 'Alice',
          password: 'secret123',
        );
        expect(registerResult.isSuccess, isTrue);

        final accountResult = await accountRepo.getCurrentAccount();
        expect(
          accountResult.valueOrNull?.balance,
          Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );
      },
    );

    test(
      'propagates a StateError instead of silently ignoring MockBankingApi initialization failure',
      () async {
        final corruptedBox = await Hive.openBox<Map>(
          AppConstants.mockBankStateBox,
        );
        await corruptedBox.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': 999,
          'activeSessionUserId': null,
          'users': <String, dynamic>{},
          'accounts': <String, dynamic>{},
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });
        await corruptedBox.close();

        await expectLater(
          AppInitializer.init(initFlutterHive: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('MockBankingApi initialization failed during startup'),
            ),
          ),
        );
      },
    );
  });

  group('AppBackendConfig & AppInitializer.initialize', () {
    test(
      'AppBackendConfig.fromEnvironment defaults to mock, parses remote, and rejects unknown modes',
      () {
        expect(AppBackendConfig.fromEnvironment().mode, BackendMode.mock);
        expect(
          AppBackendConfig.fromEnvironment(rawMode: '  REMOTE ').mode,
          BackendMode.remote,
        );
        expect(
          () => AppBackendConfig.fromEnvironment(rawMode: 'staging'),
          throwsArgumentError,
        );
      },
    );

    test(
      'BackendMode.mock opens mock state box, seeds demo recipient, and returns mockApi without invoking Supabase',
      () async {
        var supabaseInitCalls = 0;
        final result = await AppInitializer.initialize(
          config: AppBackendConfig.mock,
          initFlutterHive: false,
          supabaseInitializer: (_) async {
            supabaseInitCalls += 1;
            throw StateError('Should not be called in Mock Mode');
          },
        );

        expect(supabaseInitCalls, 0);
        expect(result.mode, BackendMode.mock);
        expect(result.mockApi, isNotNull);
        expect(result.supabaseClient, isNull);
        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isTrue);

        final stateBox = Hive.box<Map>(AppConstants.mockBankStateBox);
        expect(stateBox.containsKey(MockBankStore.stateKey), isTrue);
      },
    );

    test(
      'BackendMode.remote fails explicitly on missing SupabaseConfig without invoking initializer or opening Hive',
      () async {
        var supabaseInitCalls = 0;

        await expectLater(
          AppInitializer.initialize(
            config: AppBackendConfig.remote,
            initFlutterHive: false,
            supabaseInitializer: (_) async {
              supabaseInitCalls += 1;
              throw StateError('Should not be called when config is invalid');
            },
          ),
          throwsArgumentError,
        );

        expect(supabaseInitCalls, 0);
        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);
      },
    );

    test(
      'BackendMode.remote validates config, initializes Supabase once, and never initializes Hive or MockBankingApi',
      () async {
        var supabaseInitCalls = 0;
        SupabaseConfig? capturedConfig;
        final fakeClient = SupabaseClient(
          'https://demo-project.supabase.co',
          'sb_publishable_demo_key_123',
        );
        addTearDown(fakeClient.dispose);

        final result = await AppInitializer.initialize(
          config: AppBackendConfig.remote,
          initFlutterHive: false,
          supabaseConfig: SupabaseConfig(
            url: 'https://demo-project.supabase.co',
            anonKey: 'sb_publishable_demo_key_123',
          ),
          supabaseInitializer: (cfg) async {
            supabaseInitCalls += 1;
            capturedConfig = cfg;
            return fakeClient;
          },
        );

        expect(supabaseInitCalls, 1);
        expect(capturedConfig?.url, 'https://demo-project.supabase.co');
        expect(result.mode, BackendMode.remote);
        expect(identical(result.supabaseClient, fakeClient), isTrue);
        expect(result.mockApi, isNull);
        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);
      },
    );

    test(
      'BackendMode.remote propagates initialization errors without falling back to Mock Mode',
      () async {
        await expectLater(
          AppInitializer.initialize(
            config: AppBackendConfig.remote,
            initFlutterHive: false,
            supabaseConfig: SupabaseConfig(
              url: 'https://demo-project.supabase.co',
              anonKey: 'sb_publishable_demo_key_123',
            ),
            supabaseInitializer: (_) async {
              throw StateError('Supabase init failed');
            },
          ),
          throwsStateError,
        );

        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);
      },
    );

    testWidgets('StartupErrorApp renders explicit startup failure message', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        const StartupErrorApp(message: 'SUPABASE_URL cannot be empty.'),
      );

      expect(find.text('Startup Error'), findsOneWidget);
      expect(find.text('SUPABASE_URL cannot be empty.'), findsOneWidget);
    });
  });
}
