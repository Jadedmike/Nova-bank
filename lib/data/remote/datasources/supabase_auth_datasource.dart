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

  /// Returns the currently authenticated remote user if an active, non-expired
  /// session exists, or `null` otherwise.
  RemoteAuthUserData? getCurrentUser() {
    final session = _client.auth.currentSession;
    final user = session?.user;
    if (session == null || user == null || session.isExpired) {
      return null;
    }

    return _mapUser(user);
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
