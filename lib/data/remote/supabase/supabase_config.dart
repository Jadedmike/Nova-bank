import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Immutable environment configuration required to initialize the Remote
/// Supabase backend.
///
/// Reads compile-time `--dart-define` values (`SUPABASE_URL` and
/// `SUPABASE_ANON_KEY`) and validates them eagerly without falling back to
/// Mock Mode or embedding secrets.
final class SupabaseConfig {
  /// Compile-time environment key for the Supabase project URL.
  static const String urlEnvKey = 'SUPABASE_URL';

  /// Compile-time environment key for the public Supabase client anon/publishable key.
  static const String anonKeyEnvKey = 'SUPABASE_ANON_KEY';

  /// Validated Supabase project URL.
  final String url;

  /// Validated public Supabase anon/publishable client key.
  final String anonKey;

  const SupabaseConfig._({required this.url, required this.anonKey});

  /// Creates and validates a [SupabaseConfig].
  ///
  /// Non-local hosts require `https` when [requireHttps] is `true` (defaulting
  /// to [kReleaseMode]). Local development hosts (`localhost`, `127.0.0.1`,
  /// `::1`, `10.0.2.2`) are permitted over `http` when explicitly configured.
  factory SupabaseConfig({
    required String url,
    required String anonKey,
    bool requireHttps = kReleaseMode,
  }) {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isEmpty) {
      throw ArgumentError.value(url, urlEnvKey, '$urlEnvKey cannot be empty.');
    }

    final uri = Uri.tryParse(trimmedUrl);
    final scheme = uri?.scheme.toLowerCase();
    if (uri == null ||
        !uri.hasScheme ||
        (scheme != 'http' && scheme != 'https') ||
        uri.host.trim().isEmpty) {
      throw ArgumentError.value(
        url,
        urlEnvKey,
        '$urlEnvKey must be a valid HTTP/HTTPS URL with a non-empty host.',
      );
    }

    if (requireHttps && !_isLocalDevHost(uri.host) && scheme != 'https') {
      throw ArgumentError.value(
        url,
        urlEnvKey,
        'Release builds require an HTTPS $urlEnvKey for non-local hosts.',
      );
    }

    final trimmedAnonKey = anonKey.trim();
    if (trimmedAnonKey.isEmpty) {
      throw ArgumentError.value(
        anonKey,
        anonKeyEnvKey,
        '$anonKeyEnvKey cannot be empty.',
      );
    }

    if (trimmedAnonKey.startsWith('sb_secret_') ||
        _isServiceRoleJwt(trimmedAnonKey)) {
      throw ArgumentError.value(
        '[REDACTED]',
        anonKeyEnvKey,
        'Secret or service_role keys must never be embedded in the Flutter client.',
      );
    }

    return SupabaseConfig._(url: trimmedUrl, anonKey: trimmedAnonKey);
  }

  /// Resolves [SupabaseConfig] from compile-time `--dart-define` values.
  ///
  /// Optional [rawUrl] and [rawAnonKey] parameters allow deterministic unit
  /// testing without mutating global compile-time constants.
  factory SupabaseConfig.fromEnvironment({
    String? rawUrl,
    String? rawAnonKey,
    bool requireHttps = kReleaseMode,
  }) {
    return SupabaseConfig(
      url: rawUrl ?? const String.fromEnvironment(urlEnvKey),
      anonKey: rawAnonKey ?? const String.fromEnvironment(anonKeyEnvKey),
      requireHttps: requireHttps,
    );
  }

  static bool _isServiceRoleJwt(String token) {
    final segments = token.split('.');
    if (segments.length != 3) {
      return false;
    }

    try {
      final normalizedPayload = base64Url.normalize(segments[1]);
      final payloadJson = utf8.decode(base64Url.decode(normalizedPayload));
      final decoded = jsonDecode(payloadJson);
      return decoded is Map && decoded['role'] == 'service_role';
    } on FormatException {
      return false;
    }
  }

  static bool _isLocalDevHost(String host) {
    final normalized = host.trim().toLowerCase();
    return normalized == 'localhost' ||
        normalized == '127.0.0.1' ||
        normalized == '::1' ||
        normalized == '10.0.2.2';
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is SupabaseConfig &&
            other.url == url &&
            other.anonKey == anonKey);
  }

  @override
  int get hashCode => Object.hash(url, anonKey);

  @override
  String toString() => 'SupabaseConfig(url: $url, anonKey: [REDACTED])';
}
