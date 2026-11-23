/// Immutable domain entity representing an authenticated or registered user.
///
/// Credentials such as passwords or password hashes intentionally belong to the
/// data layer and are never exposed on domain entities.
final class User {
  /// Unique non-empty user identifier.
  final String id;

  /// Non-empty display/login username.
  final String username;

  const User._({
    required this.id,
    required this.username,
  });

  /// Creates a [User] entity after validating non-empty [id] and [username].
  factory User({
    required String id,
    required String username,
  }) {
    return User._(
      id: _requireNonEmpty(id, 'id'),
      username: _requireNonEmpty(username, 'username'),
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is User && other.id == id && other.username == username);
  }

  @override
  int get hashCode => Object.hash(id, username);

  @override
  String toString() => 'User(id: $id, username: $username)';

  static String _requireNonEmpty(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name cannot be empty.');
    }
    return value;
  }
}
