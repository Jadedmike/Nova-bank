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
  /// When [requireHttps] is `true` (defaulting to [kReleaseMode]), requires an
  /// `https` scheme and rejects local/non-routable development hosts
  /// (`localhost` including trailing-dot forms, `127.0.0.0/8`, `0.0.0.0`,
  /// `::`, `::1`, IPv4-mapped IPv6 loopback/local equivalents, and `10.0.2.2`).
  /// Local development hosts over `http` are permitted only when
  /// [requireHttps] is `false`.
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
        '[REDACTED]',
        urlEnvKey,
        '$urlEnvKey must be a valid HTTP/HTTPS URL with a non-empty host.',
      );
    }

    if (requireHttps) {
      if (_isLocalDevHost(uri.host)) {
        throw ArgumentError.value(
          '[REDACTED]',
          urlEnvKey,
          'Release builds cannot target local or non-routable hosts for $urlEnvKey.',
        );
      }
      if (scheme != 'https') {
        throw ArgumentError.value(
          '[REDACTED]',
          urlEnvKey,
          'Release builds require an HTTPS $urlEnvKey.',
        );
      }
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
    var normalized = host.trim().toLowerCase();
    if (normalized.isEmpty) {
      return false;
    }

    // Strip optional IPv6 URI brackets and zone identifiers if present.
    if (normalized.startsWith('[') && normalized.endsWith(']')) {
      normalized = normalized.substring(1, normalized.length - 1);
    }
    final zoneIndex = normalized.indexOf('%');
    if (zoneIndex != -1) {
      normalized = normalized.substring(0, zoneIndex);
    }

    // Normalize DNS trailing dots (e.g. `localhost.`).
    var dnsNormalized = normalized;
    while (dnsNormalized.endsWith('.')) {
      dnsNormalized = dnsNormalized.substring(0, dnsNormalized.length - 1);
    }
    if (dnsNormalized == 'localhost') {
      return true;
    }

    final ipv4Bytes = _tryParseIpv4Bytes(normalized);
    if (ipv4Bytes != null) {
      return _isLocalIpv4Bytes(ipv4Bytes);
    }

    final ipv6Bytes = _tryParseIpv6Bytes(normalized);
    if (ipv6Bytes != null) {
      return _isLocalIpv6Bytes(ipv6Bytes);
    }

    return false;
  }

  static List<int>? _tryParseIpv4Bytes(String host) {
    try {
      return Uri.parseIPv4Address(host);
    } on FormatException {
      return null;
    }
  }

  static List<int>? _tryParseIpv6Bytes(String host) {
    try {
      return Uri.parseIPv6Address(host);
    } on FormatException {
      return null;
    }
  }

  static bool _isLocalIpv4Bytes(List<int> bytes) {
    if (bytes.length != 4) {
      return false;
    }
    // 127.0.0.0/8 IPv4 loopback range.
    if (bytes[0] == 127) {
      return true;
    }
    // 0.0.0.0 unspecified non-routable address.
    if (bytes[0] == 0 && bytes[1] == 0 && bytes[2] == 0 && bytes[3] == 0) {
      return true;
    }
    // 10.0.2.2 Android emulator host loopback alias.
    if (bytes[0] == 10 && bytes[1] == 0 && bytes[2] == 2 && bytes[3] == 2) {
      return true;
    }
    return false;
  }

  static bool _isLocalIpv6Bytes(List<int> bytes) {
    if (bytes.length != 16) {
      return false;
    }

    // `::` (unspecified) and `::1` (loopback).
    var firstFifteenZero = true;
    for (var i = 0; i < 15; i++) {
      if (bytes[i] != 0) {
        firstFifteenZero = false;
        break;
      }
    }
    if (firstFifteenZero && (bytes[15] == 0 || bytes[15] == 1)) {
      return true;
    }

    // IPv4-mapped IPv6 (`::ffff:w.x.y.z`, bytes 0..9 == 0, bytes 10..11 == 0xff).
    var isIpv4Mapped = bytes[10] == 0xff && bytes[11] == 0xff;
    if (isIpv4Mapped) {
      for (var i = 0; i < 10; i++) {
        if (bytes[i] != 0) {
          isIpv4Mapped = false;
          break;
        }
      }
    }
    if (isIpv4Mapped) {
      return _isLocalIpv4Bytes(bytes.sublist(12, 16));
    }

    return false;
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
