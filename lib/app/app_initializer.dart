import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/constants/app_constants.dart';
import '../core/domain/money.dart';
import '../core/errors/result.dart';
import '../data/mock_backend/mock_bank_config.dart';
import '../data/mock_backend/mock_bank_store.dart';
import '../data/mock_backend/mock_banking_api.dart';
import '../data/remote/supabase/supabase_config.dart';
import 'backend_mode.dart';

/// Asynchronous initializer callback creating a [SupabaseClient] from
/// validated [SupabaseConfig].
typedef SupabaseInitializerFn =
    Future<SupabaseClient> Function(SupabaseConfig config);

/// Result returned by [AppInitializer.initialize] for root DI composition.
///
/// Represents mutually exclusive Mock or Remote backend initialization states.
final class AppInitializationResult {
  final BackendMode mode;
  final MockBankingApi? mockApi;
  final SupabaseClient? supabaseClient;

  const AppInitializationResult._({
    required this.mode,
    this.mockApi,
    this.supabaseClient,
  });

  const AppInitializationResult.mock(MockBankingApi api)
    : this._(mode: BackendMode.mock, mockApi: api);

  const AppInitializationResult.remote(SupabaseClient client)
    : this._(mode: BackendMode.remote, supabaseClient: client);
}

class AppInitializer {
  AppInitializer._();

  static const String _startupCurrencyCode = 'USD';
  static const int _initialUserBalanceMinorUnits = 500000;
  static const String _demoRecipientAccountId = 'NB-100001';
  static const int _demoRecipientInitialBalanceMinorUnits = 100000;

  /// Initializes the application backend according to [config].
  ///
  /// In [BackendMode.mock], initializes Hive and returns the seeded
  /// [MockBankingApi] without reading Supabase configuration or initializing
  /// Supabase. In [BackendMode.remote], validates [SupabaseConfig], initializes
  /// Supabase once, and returns the [SupabaseClient] without touching Hive or
  /// falling back to Mock Mode.
  static Future<AppInitializationResult> initialize({
    AppBackendConfig config = AppBackendConfig.mock,
    bool initFlutterHive = true,
    SupabaseConfig? supabaseConfig,
    SupabaseInitializerFn? supabaseInitializer,
    bool isReleaseMode = kReleaseMode,
  }) async {
    switch (config.mode) {
      case BackendMode.mock:
        if (isReleaseMode) {
          throw StateError(
            'BackendMode.mock is not permitted in release builds.',
          );
        }
        final api = await init(initFlutterHive: initFlutterHive);
        return AppInitializationResult.mock(api);
      case BackendMode.remote:
        final resolvedConfig =
            supabaseConfig ??
            SupabaseConfig.fromEnvironment(requireHttps: isReleaseMode);
        final client =
            await (supabaseInitializer ?? _defaultSupabaseInitialize)(
              resolvedConfig,
            );
        return AppInitializationResult.remote(client);
    }
  }

  static Future<SupabaseClient> _defaultSupabaseInitialize(
    SupabaseConfig config,
  ) async {
    final supabase = await Supabase.initialize(
      url: config.url,
      publishableKey: config.anonKey,
    );
    return supabase.client;
  }

  static Future<MockBankingApi> init({bool initFlutterHive = true}) async {
    if (initFlutterHive) {
      await Hive.initFlutter();
    }

    final stateBox = await Hive.openBox<Map>(AppConstants.mockBankStateBox);
    final config = MockBankConfig(
      currencyCode: _startupCurrencyCode,
      initialUserBalance: Money.fromMinorUnits(
        _initialUserBalanceMinorUnits,
        currencyCode: _startupCurrencyCode,
      ),
      demoRecipientAccountId: _demoRecipientAccountId,
      demoRecipientInitialBalance: Money.fromMinorUnits(
        _demoRecipientInitialBalanceMinorUnits,
        currencyCode: _startupCurrencyCode,
      ),
    );
    final store = MockBankStore(box: stateBox, config: config);
    final api = MockBankingApi(store: store);

    final initResult = await api.initialize();
    switch (initResult) {
      case Success<void>():
        return api;
      case Failure<void>(:final failure):
        throw StateError(
          'MockBankingApi initialization failed during startup: $failure',
        );
    }
  }
}
