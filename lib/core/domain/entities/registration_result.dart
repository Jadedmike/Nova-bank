import 'user.dart';

/// Outcome of a successful user registration request.
///
/// Separates immediate authenticated sessions (e.g. Mock Mode or Remote Mode
/// with email confirmation disabled) from pending email confirmation flows.
sealed class RegistrationResult {
  const RegistrationResult();
}

/// Registration succeeded and produced an active authenticated [user] session.
final class RegistrationAuthenticated extends RegistrationResult {
  /// Authenticated user returned by registration.
  final User user;

  const RegistrationAuthenticated(this.user);

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is RegistrationAuthenticated && other.user == user);
  }

  @override
  int get hashCode => user.hashCode;

  @override
  String toString() => 'RegistrationAuthenticated($user)';
}

/// Registration succeeded, but [email] must be confirmed before a session is
/// issued.
final class RegistrationConfirmationRequired extends RegistrationResult {
  /// Email address awaiting confirmation.
  final String email;

  const RegistrationConfirmationRequired({required this.email});

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is RegistrationConfirmationRequired && other.email == email);
  }

  @override
  int get hashCode => email.hashCode;

  @override
  String toString() => 'RegistrationConfirmationRequired(email: $email)';
}
