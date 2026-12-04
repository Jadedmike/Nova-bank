/// Immutable domain entity representing an authenticated or registered user.
///
/// Credentials such as passwords or password hashes intentionally belong to the
/// data layer and are never exposed on domain entities.
final class User {
  /// Unique non-empty user identifier.
  final String id;

  /// Primary email address for email-based authentication, or `null` for legacy
  /// username-only persisted records.
  final String? email;

  /// Optional profile/display username.
  final String? username;

  const User._({required this.id, this.email, this.username});

  /// Creates a [User] entity after validating non-empty [id] and ensuring at
  /// least one of [email] or [username] is non-empty.
  factory User({required String id, String? email, String? username}) {
    final validId = _requireNonEmpty(id, 'id');
    final validEmail = _normalizeOptional(email, 'email');
    final validUsername = _normalizeOptional(username, 'username');

    if (validEmail == null && validUsername == null) {
      throw ArgumentError(
        'User must provide at least a non-empty email or username.',
      );
    }

    return User._(id: validId, email: validEmail, username: validUsername);
  }

  /// Best available human-readable identity for display purposes.
  String get displayIdentity => email ?? username ?? id;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is User &&
            other.id == id &&
            other.email == email &&
            other.username == username);
  }

  @override
  int get hashCode => Object.hash(id, email, username);

  @override
  String toString() => 'User(id: $id, email: $email, username: $username)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }

  static String? _normalizeOptional(String? value, String name) {
    if (value == null) {
      return null;
    }
    if (value.trim().isEmpty) {
      throw ArgumentError.value(
        value,
        name,
        '$name cannot be empty or whitespace when provided.',
      );
    }
    return value;
  }
}
