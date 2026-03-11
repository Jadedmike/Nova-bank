class Validators {
  Validators._();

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