import 'package:hive_flutter/hive_flutter.dart';

import '../core/constants/app_constants.dart';
import '../core/domain/money.dart';
import '../core/errors/result.dart';
import '../data/mock_backend/mock_bank_config.dart';
import '../data/mock_backend/mock_bank_store.dart';
import '../data/mock_backend/mock_banking_api.dart';
import 'backend_mode.dart';

/// Result returned by [AppInitializer.initialize] for root DI composition.
final class AppInitializationResult {
  final BackendMode mode;
  final MockBankingApi? mockApi;

  const AppInitializationResult._({required this.mode, this.mockApi});

  const AppInitializationResult.mock(MockBankingApi api)
    : this._(mode: BackendMode.mock, mockApi: api);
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
  /// [MockBankingApi]. In [BackendMode.remote], refuses to initialize Hive or
  /// fall back to Mock Mode and throws [RemoteBackendUnavailableException].
  static Future<AppInitializationResult> initialize({
    AppBackendConfig config = AppBackendConfig.mock,
    bool initFlutterHive = true,
  }) async {
    switch (config.mode) {
      case BackendMode.mock:
        final api = await init(initFlutterHive: initFlutterHive);
        return AppInitializationResult.mock(api);
      case BackendMode.remote:
        throw const RemoteBackendUnavailableException();
    }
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
