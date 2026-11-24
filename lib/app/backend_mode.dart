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
  /// Defaults to [BackendMode.mock] when unset; throws an [ArgumentError] if
  /// an unrecognized value is supplied instead of silently falling back.
  factory AppBackendConfig.fromEnvironment({String? rawMode}) {
    final value =
        (rawMode ??
                const String.fromEnvironment(
                  backendModeEnvKey,
                  defaultValue: 'mock',
                ))
            .trim()
            .toLowerCase();

    return switch (value) {
      'mock' => AppBackendConfig.mock,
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
