import 'dart:io';

import 'package:bank_systm/app/app_initializer.dart';
import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/locale_provider.dart';
import 'package:bank_systm/core/constants/app_constants.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/remote/supabase/supabase_config.dart';
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:material_ui/material_ui.dart';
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

  group('Phase 03.5.1 — Release Backend Safety', () {
    test(
      'Debug and Profile builds (isReleaseMode: false) preserve mock default when unset and accept remote',
      () {
        // Debug/Profile with unset / empty backend env defaults to mock.
        expect(
          AppBackendConfig.fromEnvironment(isReleaseMode: false).mode,
          BackendMode.mock,
        );
        expect(
          AppBackendConfig.fromEnvironment(
            rawMode: '',
            isReleaseMode: false,
          ).mode,
          BackendMode.mock,
        );
        expect(
          AppBackendConfig.fromEnvironment(
            rawMode: 'mock',
            isReleaseMode: false,
          ).mode,
          BackendMode.mock,
        );
        expect(
          AppBackendConfig.fromEnvironment(
            rawMode: 'remote',
            isReleaseMode: false,
          ).mode,
          BackendMode.remote,
        );
      },
    );

    test(
      'Release builds (isReleaseMode: true) reject missing, mock, and invalid backend values',
      () {
        expect(
          () => AppBackendConfig.fromEnvironment(
            rawMode: '',
            isReleaseMode: true,
          ),
          throwsArgumentError,
        );
        expect(
          () => AppBackendConfig.fromEnvironment(
            rawMode: '   ',
            isReleaseMode: true,
          ),
          throwsArgumentError,
        );
        expect(
          () => AppBackendConfig.fromEnvironment(
            rawMode: 'mock',
            isReleaseMode: true,
          ),
          throwsArgumentError,
        );
        expect(
          () => AppBackendConfig.fromEnvironment(
            rawMode: ' MOCK ',
            isReleaseMode: true,
          ),
          throwsArgumentError,
        );
        expect(
          () => AppBackendConfig.fromEnvironment(
            rawMode: 'staging',
            isReleaseMode: true,
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'Release builds reject AppInitializer.initialize with BackendMode.mock without opening Hive',
      () async {
        await expectLater(
          AppInitializer.initialize(
            config: AppBackendConfig.mock,
            initFlutterHive: false,
            isReleaseMode: true,
          ),
          throwsStateError,
        );

        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);
      },
    );

    test(
      'Release builds accept explicit remote with valid HTTPS SupabaseConfig and never touch Hive',
      () async {
        final config = AppBackendConfig.fromEnvironment(
          rawMode: 'remote',
          isReleaseMode: true,
        );
        expect(config.mode, BackendMode.remote);

        final fakeClient = SupabaseClient(
          'https://prod-project.supabase.co',
          'sb_publishable_prod_key_123',
        );
        addTearDown(fakeClient.dispose);

        var supabaseInitCalls = 0;
        final result = await AppInitializer.initialize(
          config: config,
          initFlutterHive: false,
          isReleaseMode: true,
          supabaseConfig: SupabaseConfig(
            url: 'https://prod-project.supabase.co',
            anonKey: 'sb_publishable_prod_key_123',
            requireHttps: true,
          ),
          supabaseInitializer: (_) async {
            supabaseInitCalls += 1;
            return fakeClient;
          },
        );

        expect(supabaseInitCalls, 1);
        expect(result.mode, BackendMode.remote);
        expect(identical(result.supabaseClient, fakeClient), isTrue);
        expect(result.mockApi, isNull);
        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);
      },
    );

    test(
      'Release builds reject missing or invalid SupabaseConfig (HTTP, localhost, privileged key) without falling back to Hive',
      () async {
        var supabaseInitCalls = 0;

        // Missing SupabaseConfig in Release mode
        await expectLater(
          AppInitializer.initialize(
            config: AppBackendConfig.remote,
            initFlutterHive: false,
            isReleaseMode: true,
            supabaseInitializer: (_) async {
              supabaseInitCalls += 1;
              throw StateError('Should not be called');
            },
          ),
          throwsArgumentError,
        );
        expect(supabaseInitCalls, 0);
        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isFalse);

        // HTTP URL rejected in Release mode
        expect(
          () => SupabaseConfig(
            url: 'http://prod-project.supabase.co',
            anonKey: 'sb_publishable_prod_key_123',
            requireHttps: true,
          ),
          throwsArgumentError,
        );

        // Localhost rejected in Release mode
        expect(
          () => SupabaseConfig(
            url: 'https://localhost:54321',
            anonKey: 'sb_publishable_prod_key_123',
            requireHttps: true,
          ),
          throwsArgumentError,
        );

        // Privileged secret key rejected in Release mode
        expect(
          () => SupabaseConfig(
            url: 'https://prod-project.supabase.co',
            anonKey: 'sb_secret_never_embed_in_client',
            requireHttps: true,
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('Phase 03.5.1 — Startup Error Sanitization', () {
    test(
      'Debug/Profile builds retain ArgumentError and StateError diagnostic details',
      () {
        final argError = ArgumentError(
          'Release builds require explicit NOVA_BANK_BACKEND=remote.',
        );
        final stateError = StateError(
          'MockBankingApi initialization failed during startup',
        );

        expect(
          formatStartupError(
            argError,
            AppSupportedLocales.english,
            isReleaseMode: false,
          ),
          contains('NOVA_BANK_BACKEND=remote'),
        );
        expect(
          formatStartupError(
            stateError,
            AppSupportedLocales.english,
            isReleaseMode: false,
          ),
          contains('MockBankingApi initialization failed'),
        );
      },
    );

    test(
      'Release builds sanitize ArgumentError, StateError, and arbitrary exceptions without exposing internal details',
      () {
        const sensitiveMessage =
            'Failed connecting to https://internal.db.local/secret?token=abc123\n#0 main (package:bank_systm/main.dart:19)';
        final errors = <Object>[
          ArgumentError(sensitiveMessage),
          StateError(sensitiveMessage),
          Exception(sensitiveMessage),
        ];

        for (final locale in <Locale>[
          AppSupportedLocales.english,
          AppSupportedLocales.arabic,
        ]) {
          final expectedGeneric = lookupAppLocalizations(
            locale,
          ).startupErrorReleaseGeneric;

          for (final error in errors) {
            final formatted = formatStartupError(
              error,
              locale,
              isReleaseMode: true,
            );
            expect(formatted, expectedGeneric);
            expect(formatted, isNot(contains('internal.db.local')));
            expect(formatted, isNot(contains('abc123')));
            expect(formatted, isNot(contains('main.dart')));
            expect(formatted, isNot(contains('ArgumentError')));
            expect(formatted, isNot(contains('StateError')));
          }
        }
      },
    );

    testWidgets(
      'StartupErrorApp renders sanitized localized message in English LTR and Arabic RTL for Release errors',
      (WidgetTester tester) async {
        final sensitiveError = StateError(
          'Secret leak: https://secret.internal.example/key=xyz987',
        );

        for (final locale in <Locale>[
          AppSupportedLocales.english,
          AppSupportedLocales.arabic,
        ]) {
          final l10n = lookupAppLocalizations(locale);
          final message = formatStartupError(
            sensitiveError,
            locale,
            isReleaseMode: true,
          );

          await tester.pumpWidget(
            StartupErrorApp(message: message, locale: locale),
          );
          await tester.pumpAndSettle();

          expect(find.text(l10n.startupErrorTitle), findsOneWidget);
          expect(find.text(l10n.startupErrorReleaseGeneric), findsOneWidget);
          expect(find.textContaining('secret.internal.example'), findsNothing);
          expect(find.textContaining('xyz987'), findsNothing);

          final scaffoldElement = tester.element(find.byType(Scaffold));
          expect(
            Directionality.of(scaffoldElement),
            locale == AppSupportedLocales.arabic
                ? TextDirection.rtl
                : TextDirection.ltr,
          );
        }
      },
    );
  });
}
