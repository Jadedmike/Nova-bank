import 'package:flutter/foundation.dart';

/// Explicit backend execution mode for Nova Bank.
enum BackendMode {
  /// Local Hive-backed simulation using [MockBankingApi].
  mock,

  /// Future remote Supabase + PostgreSQL backend.
  remote,
}

/// Immutable startup configuration specifying which [BackendMode] to boot.
final class AppBackendConfig {
  /// Compile-time environment key used to override the default backend mode.
  static const String backendModeEnvKey = 'NOVA_BANK_BACKEND';

  /// Selected backend mode; defaults to [BackendMode.mock].
  final BackendMode mode;

  const AppBackendConfig({this.mode = BackendMode.mock});

  /// Explicit Mock Mode configuration.
  static const AppBackendConfig mock = AppBackendConfig(mode: BackendMode.mock);

  /// Explicit Remote Mode configuration.
  static const AppBackendConfig remote = AppBackendConfig(
    mode: BackendMode.remote,
  );

  /// Resolves [AppBackendConfig] from `--dart-define=NOVA_BANK_BACKEND=...`.
  ///
  /// In Debug and Profile builds (`isReleaseMode == false`), defaults to
  /// [BackendMode.mock] when unset and accepts `mock` or `remote`.
  ///
  /// In Release builds (`isReleaseMode == true`, defaulting to [kReleaseMode]),
  /// never silently falls back to [BackendMode.mock]: requires an explicit
  /// `remote` value and rejects missing, `mock`, or unrecognized values.
  factory AppBackendConfig.fromEnvironment({
    String? rawMode,
    bool isReleaseMode = kReleaseMode,
  }) {
    final value = (rawMode ?? const String.fromEnvironment(backendModeEnvKey))
        .trim()
        .toLowerCase();

    if (isReleaseMode) {
      if (value.isEmpty) {
        throw ArgumentError.value(
          '',
          backendModeEnvKey,
          'Release builds require explicit $backendModeEnvKey=remote.',
        );
      }
      if (value == 'mock') {
        throw ArgumentError.value(
          value,
          backendModeEnvKey,
          'Release builds cannot use BackendMode.mock.',
        );
      }
      if (value == 'remote') {
        return AppBackendConfig.remote;
      }
      throw ArgumentError.value(
        value,
        backendModeEnvKey,
        'Unsupported backend mode "$value". Release builds require "remote".',
      );
    }

    return switch (value) {
      '' || 'mock' => AppBackendConfig.mock,
      'remote' => AppBackendConfig.remote,
      _ => throw ArgumentError.value(
        value,
        backendModeEnvKey,
        'Unsupported backend mode "$value". Expected "mock" or "remote".',
      ),
    };
  }
}

/// Thrown when [BackendMode.remote] is selected before remote repositories and
/// backend initialization are implemented.
final class RemoteBackendUnavailableException implements Exception {
  final String message;

  const RemoteBackendUnavailableException([
    this.message =
        'Remote backend is not implemented in Phase 01 and will not fall back to Mock Mode.',
  ]);

  @override
  String toString() => 'RemoteBackendUnavailableException: $message';
}
