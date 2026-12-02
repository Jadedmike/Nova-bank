import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Sanitized remote user projection extracted from Supabase Auth without
/// leaking SDK [supabase.User] or [supabase.Session] types into Domain.
final class RemoteAuthUserData {
  final String id;
  final String? email;
  final String? username;

  const RemoteAuthUserData({required this.id, this.email, this.username});
}

/// Outcome of a remote Supabase Auth sign-up call.
sealed class RemoteSignUpOutcome {
  const RemoteSignUpOutcome();
}

/// Sanitized authentication lifecycle events emitted by Supabase Auth.
///
/// Never exposes SDK [supabase.AuthState], [supabase.Session], or tokens.
enum RemoteAuthSessionEvent {
  initialSession,
  signedIn,
  signedOut,
  tokenRefreshed,
  other,
}

/// Remote sign-up succeeded and produced an active authenticated session.
final class RemoteSignUpAuthenticated extends RemoteSignUpOutcome {
  final RemoteAuthUserData user;

  const RemoteSignUpAuthenticated(this.user);
}

/// Remote sign-up succeeded, but email confirmation is required before a
/// session can be issued.
final class RemoteSignUpConfirmationRequired extends RemoteSignUpOutcome {
  final String email;

  const RemoteSignUpConfirmationRequired({required this.email});
}

/// Thin wrapper over the injected [supabase.SupabaseClient] Auth SDK.
///
/// Never initializes Supabase, never creates a second client, and never
/// queries database tables or `auth.users`.
class SupabaseAuthDataSource {
  final supabase.SupabaseClient _client;

  const SupabaseAuthDataSource({required supabase.SupabaseClient client})
    : _client = client;

  /// Registers a user via Supabase Auth email/password sign-up.
  Future<RemoteSignUpOutcome> signUp({
    required String email,
    required String password,
    String? username,
  }) async {
    final trimmedUsername = username?.trim();
    final response = await _client.auth.signUp(
      email: email,
      password: password,
      data: (trimmedUsername != null && trimmedUsername.isNotEmpty)
          ? <String, dynamic>{'username': trimmedUsername}
          : null,
    );

    final user = response.user;
    if (user == null) {
      throw const supabase.AuthException(
        'Missing user in signUp response.',
        code: 'unexpected_failure',
      );
    }

    if (response.session != null) {
      return RemoteSignUpAuthenticated(_mapUser(user));
    }

    // When session is null (including Supabase's empty-identities
    // anti-enumeration response), return a generic confirmation-required
    // outcome rather than disclosing account existence.
    return RemoteSignUpConfirmationRequired(
      email: _nonEmptyOrNull(user.email) ?? email,
    );
  }

  /// Authenticates an existing user via Supabase Auth email/password sign-in.
  Future<RemoteAuthUserData> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );

    final user = response.user;
    final session = response.session;
    if (user == null || session == null) {
      throw supabase.AuthSessionMissingException();
    }

    return _mapUser(user);
  }

  /// Signs out the active Supabase Auth session.
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  static const Set<String> _unrecoverableSessionErrorCodes = <String>{
    'refresh_token_not_found',
    'refresh_token_already_used',
    'invalid_refresh_token',
    'invalid_grant',
    'session_expired',
    'session_not_found',
    'bad_jwt',
  };

  /// Returns the currently authenticated remote user if an active session
  /// exists or an expired persisted session can be refreshed via Supabase
  /// GoTrue, or `null` when unauthenticated or the session cannot be refreshed.
  ///
  /// Transport, network, timeout, HTTP 404/408/429/5xx, and API-key or
  /// configuration errors propagate to the repository boundary so callers can
  /// distinguish transient or configuration failures from an unauthenticated
  /// state.
  FutureOr<RemoteAuthUserData?> getCurrentUser() async {
    final supabase.Session? session;
    try {
      session = await _client.auth.getSession();
    } on supabase.AuthSessionMissingException {
      return null;
    } on supabase.AuthInvalidJwtException {
      return null;
    } on supabase.AuthApiException catch (error) {
      if (_isUnrecoverableSessionApiError(error)) {
        return null;
      }
      rethrow;
    }

    if (session == null || session.isExpired) {
      return null;
    }

    return _mapUser(session.user);
  }

  static bool _isUnrecoverableSessionApiError(supabase.AuthApiException error) {
    final code = error.code?.trim().toLowerCase();
    if (code != null && _unrecoverableSessionErrorCodes.contains(code)) {
      return true;
    }

    // GoTrue may return `validation_failed` when a persisted refresh token is
    // malformed or rejected during refresh; classify it narrowly so unrelated
    // validation or request errors still propagate.
    if (code == 'validation_failed') {
      final message = error.message.toLowerCase();
      return message.contains('refresh') ||
          message.contains('session') ||
          message.contains('token');
    }

    return false;
  }

  static RemoteAuthUserData _mapUser(supabase.User user) {
    final id = user.id.trim();
    if (id.isEmpty) {
      throw const supabase.AuthException(
        'Authenticated user record is missing an id.',
        code: 'unexpected_failure',
      );
    }

    final email = _nonEmptyOrNull(user.email);
    final rawUsername = user.userMetadata?['username'];
    final username = rawUsername is String
        ? _nonEmptyOrNull(rawUsername)
        : null;

    if (email == null && username == null) {
      throw const supabase.AuthException(
        'Authenticated user record is missing identity attributes.',
        code: 'unexpected_failure',
      );
    }

    return RemoteAuthUserData(id: id, email: email, username: username);
  }

  static String? _nonEmptyOrNull(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    return trimmed;
  }
}

/// Exposes sanitized GoTrue auth lifecycle events on [SupabaseAuthDataSource]
/// without altering the class interface implemented by existing repository test stubs.
extension SupabaseAuthSessionStream on SupabaseAuthDataSource {
  /// Stream of sanitized authentication lifecycle events from Supabase GoTrue.
  ///
  /// Absorbs background stream errors so they do not surface as unhandled zone
  /// exceptions (unrecoverable revocations emit
  /// [supabase.AuthChangeEvent.signedOut]).
  Stream<RemoteAuthSessionEvent> get authStateChanges {
    return _client.auth.onAuthStateChange
        .handleError((Object _, StackTrace _) {})
        .map(_mapAuthStateEvent);
  }

  static RemoteAuthSessionEvent _mapAuthStateEvent(supabase.AuthState state) {
    final hasActiveSession = state.session != null && !state.session!.isExpired;
    switch (state.event) {
      case supabase.AuthChangeEvent.initialSession:
        return RemoteAuthSessionEvent.initialSession;
      case supabase.AuthChangeEvent.signedIn:
        return hasActiveSession
            ? RemoteAuthSessionEvent.signedIn
            : RemoteAuthSessionEvent.other;
      case supabase.AuthChangeEvent.signedOut:
        return RemoteAuthSessionEvent.signedOut;
      case supabase.AuthChangeEvent.tokenRefreshed:
        return hasActiveSession
            ? RemoteAuthSessionEvent.tokenRefreshed
            : RemoteAuthSessionEvent.signedOut;
      case supabase.AuthChangeEvent.passwordRecovery:
      case supabase.AuthChangeEvent.userUpdated:
      case supabase.AuthChangeEvent.mfaChallengeVerified:
      // ignore: deprecated_member_use
      case supabase.AuthChangeEvent.userDeleted:
        return RemoteAuthSessionEvent.other;
    }
  }
}
