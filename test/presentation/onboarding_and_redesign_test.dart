import 'dart:typed_data';

import 'package:bank_systm/app/app.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/locale_provider.dart';
import 'package:bank_systm/app/providers/onboarding_provider.dart';
import 'package:bank_systm/app/router/app_router.dart';
import 'package:bank_systm/app/router/app_routes.dart';
import 'package:bank_systm/app/router/auth_navigation_notifier.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/l10n/l10n.dart';
import 'package:bank_systm/presentation/screens/auth/auth_choice_screen.dart';
import 'package:bank_systm/presentation/screens/auth/login_screen.dart';
import 'package:bank_systm/presentation/screens/auth/register_screen.dart';
import 'package:bank_systm/presentation/screens/home/dashboard_screen.dart';
import 'package:bank_systm/presentation/screens/onboarding/get_started_screen.dart';
import 'package:bank_systm/presentation/widgets/nova_card_artwork.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const boxName = 'nova_onboarding_redesign_test_box';
  late Box<Map> box;
  late MockBankingApi api;

  Future<void> initBackend() async {
    await Hive.close();
    box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
    final config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: Money.fromMinorUnits(
        100000,
        currencyCode: 'USD',
      ),
    );
    final store = MockBankStore(box: box, config: config);
    api = MockBankingApi(store: store);
    await api.initialize();
  }

  tearDown(() async {
    await Hive.close();
  });

  group('Onboarding & Auth Redirect Invariants (resolveAppRedirect)', () {
    test(
      'fresh install (hasCompletedOnboarding: false) routes unauthenticated users to Get Started with no loops',
      () {
        for (final status in const <AuthNavigationStatus>[
          AuthNavigationStatus.unauthenticatedHasUsers,
          AuthNavigationStatus.unauthenticatedNoUsers,
        ]) {
          for (final loc in const <String>[
            AppRoutes.rootPath,
            AppRoutes.splashPath,
            AppRoutes.authChoicePath,
            AppRoutes.loginPath,
            AppRoutes.registerPath,
            AppRoutes.dashboardPath,
          ]) {
            final redirect = resolveAppRedirect(
              authStatus: status,
              location: loc,
              hasRouteError: false,
              hasCompletedOnboarding: false,
            );
            expect(redirect, AppRoutes.getStartedPath);
          }

          expect(
            resolveAppRedirect(
              authStatus: status,
              location: AppRoutes.getStartedPath,
              hasRouteError: false,
              hasCompletedOnboarding: false,
            ),
            isNull,
          );
        }
      },
    );

    test(
      'authenticated user always goes to Dashboard even if onboarding flag is false',
      () {
        for (final loc in const <String>[
          AppRoutes.rootPath,
          AppRoutes.splashPath,
          AppRoutes.getStartedPath,
          AppRoutes.authChoicePath,
          AppRoutes.loginPath,
          AppRoutes.registerPath,
        ]) {
          expect(
            resolveAppRedirect(
              authStatus: AuthNavigationStatus.authenticated,
              location: loc,
              hasRouteError: false,
              hasCompletedOnboarding: false,
            ),
            AppRoutes.dashboardPath,
          );
        }
      },
    );

    test(
      'completed onboarding redirects /get-started to /auth and keeps protected /dashboard blocked when signed out',
      () {
        expect(
          resolveAppRedirect(
            authStatus: AuthNavigationStatus.unauthenticatedHasUsers,
            location: AppRoutes.getStartedPath,
            hasRouteError: false,
            hasCompletedOnboarding: true,
          ),
          AppRoutes.authChoicePath,
        );
        expect(
          resolveAppRedirect(
            authStatus: AuthNavigationStatus.unauthenticatedHasUsers,
            location: AppRoutes.authChoicePath,
            hasRouteError: false,
            hasCompletedOnboarding: true,
          ),
          isNull,
        );
        expect(
          resolveAppRedirect(
            authStatus: AuthNavigationStatus.unauthenticatedHasUsers,
            location: AppRoutes.dashboardPath,
            hasRouteError: false,
            hasCompletedOnboarding: true,
          ),
          AppRoutes.loginPath,
        );
      },
    );
  });

  group('First-Launch Onboarding & Auth Choice User Journey', () {
    testWidgets(
      'fresh install shows Get Started with exact copy and dual NOVA BANK cards, then navigates to Auth Choice -> Sign In',
      (tester) async {
        await initBackend();
        final onboardingStorage = InMemoryOnboardingPreferencesStorage(
          initialCompleted: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              onboardingPreferencesStorageProvider.overrideWithValue(
                onboardingStorage,
              ),
              initialOnboardingCompletedProvider.overrideWithValue(false),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GetStartedScreen), findsOneWidget);
        expect(find.byType(NovaBankHeroCards), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(NovaBankHeroCards),
            matching: find.text('NOVA BANK'),
          ),
          findsNWidgets(2),
        );
        expect(
          find.text(
            'Send, receive, and organize your finances with zero friction.',
          ),
          findsOneWidget,
        );
        expect(find.text('Get Started'), findsOneWidget);

        await tester.ensureVisible(find.text('Get Started'));
        await tester.tap(find.text('Get Started'));
        await tester.pumpAndSettle();

        expect(await onboardingStorage.readOnboardingCompleted(), isTrue);
        expect(find.byType(AuthChoiceScreen), findsOneWidget);
        expect(find.text('Sign In'), findsOneWidget);
        expect(find.text('Sign Up'), findsOneWidget);

        await tester.ensureVisible(find.text('Sign In'));
        await tester.tap(find.text('Sign In'));
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'Get Started -> Auth Choice -> Sign Up opens RegisterScreen and persists onboarding across restart',
      (tester) async {
        await initBackend();
        final onboardingStorage = InMemoryOnboardingPreferencesStorage(
          initialCompleted: false,
        );

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('first-launch'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              onboardingPreferencesStorageProvider.overrideWithValue(
                onboardingStorage,
              ),
              initialOnboardingCompletedProvider.overrideWithValue(false),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Get Started'));
        await tester.tap(find.text('Get Started'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign Up'));
        await tester.tap(find.text('Sign Up'));
        await tester.pumpAndSettle();

        expect(find.byType(RegisterScreen), findsOneWidget);

        // Simulate app restart after onboarding was persisted.
        final persisted = await loadOnboardingCompleted(onboardingStorage);
        expect(persisted, isTrue);

        await api.register(
          email: 'alice@example.com',
          username: 'Alice',
          password: 'secret123',
        );
        await api.logout();

        await tester.pumpWidget(
          ProviderScope(
            key: const ValueKey<String>('restarted-signed-out'),
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              onboardingPreferencesStorageProvider.overrideWithValue(
                onboardingStorage,
              ),
              initialOnboardingCompletedProvider.overrideWithValue(persisted),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(GetStartedScreen), findsNothing);
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'authenticated returning user goes directly to Dashboard and logout returns to Authentication (not Get Started)',
      (tester) async {
        await initBackend();
        await api.register(
          email: 'bob@example.com',
          username: 'Bob',
          password: 'secret123',
        );
        final onboardingStorage = InMemoryOnboardingPreferencesStorage(
          initialCompleted: true,
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              mockBankingApiProvider.overrideWithValue(api),
              onboardingPreferencesStorageProvider.overrideWithValue(
                onboardingStorage,
              ),
              initialOnboardingCompletedProvider.overrideWithValue(true),
            ],
            child: const NovaBankApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.byType(GetStartedScreen), findsNothing);

        await tester.tap(find.byIcon(Icons.logout).first);
        await tester.pumpAndSettle();

        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.byType(GetStartedScreen), findsNothing);
      },
    );
  });

  group('Onboarding & Auth Choice — Responsive & Arabic RTL Checks', () {
    for (final locale in const <Locale>[
      AppSupportedLocales.english,
      AppSupportedLocales.arabic,
    ]) {
      for (final size in const <Size>[Size(320, 640), Size(390, 844)]) {
        testWidgets(
          'GetStartedScreen and AuthChoiceScreen render without overflow in ${locale.languageCode} at ${size.width.toInt()}x${size.height.toInt()} with 2.0x text',
          (tester) async {
            await initBackend();
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            await tester.pumpWidget(
              ProviderScope(
                overrides: [
                  mockBankingApiProvider.overrideWithValue(api),
                  initialLocaleProvider.overrideWithValue(locale),
                  initialOnboardingCompletedProvider.overrideWithValue(false),
                ],
                child: MediaQuery(
                  data: MediaQueryData(
                    size: size,
                    textScaler: const TextScaler.linear(2.0),
                  ),
                  child: const NovaBankApp(),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.byType(GetStartedScreen), findsOneWidget);
            expect(tester.takeException(), isNull);

            final l10n = lookupAppLocalizations(locale);
            await tester.ensureVisible(find.text(l10n.getStartedButton));
            await tester.tap(find.text(l10n.getStartedButton));
            await tester.pumpAndSettle();

            expect(find.byType(AuthChoiceScreen), findsOneWidget);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  });
}
