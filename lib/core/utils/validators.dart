class Validators {
  Validators._();

  static final RegExp _emailPattern = RegExp(
    r'^[^\s@]+@[^\s@.]+(?:\.[^\s@.]+)+$',
  );

  /// Normalizes an email address by trimming surrounding whitespace and
  /// lowercasing.
  static String normalizeEmail(String email) => email.trim().toLowerCase();

  /// Validates an email address without applying username length rules.
  static String? validateEmail(String email) {
    final trimmed = email.trim();
    if (trimmed.isEmpty) {
      return 'Email cannot be empty';
    }

    if (!_emailPattern.hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }

    return null;
  }

  static String? validateUsername(String username) {
    if (username.trim().isEmpty) {
      return 'Username cannot be empty';
    }

    if (username.trim().length < 3) {
      return 'Username must be at least 3 characters';
    }

    return null;
  }

  static String? validatePassword(String password) {
    if (password.isEmpty) {
      return 'Password cannot be empty';
    }

    if (password.length < 6) {
      return 'Password must be at least 6 characters';
    }

    return null;
  }
}
