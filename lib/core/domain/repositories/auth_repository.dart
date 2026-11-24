import '../../errors/result.dart';
import '../entities/registration_result.dart';
import '../entities/user.dart';

/// Domain contract for user registration, credential authentication, and
/// active session lifecycle.
///
/// Implementations must distinguish whether registered users exist in storage
/// ([hasRegisteredUsers]) from whether a user currently holds an active
/// authenticated session ([getCurrentUser]). Password handling belongs strictly
/// in the data/backend layer and is never exposed in domain entities.
abstract interface class AuthRepository {
  /// Returns whether at least one registered user exists.
  Future<Result<bool>> hasRegisteredUsers();

  /// Returns the currently authenticated [User] for the active session, or
  /// `null` when no session is active.
  Future<Result<User?>> getCurrentUser();

  /// Registers a new user by [email] and [password] (with optional [username]),
  /// returning either [RegistrationAuthenticated] when a session is active or
  /// [RegistrationConfirmationRequired] when email confirmation is pending.
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  });

  /// Authenticates an existing user by [email] and [password] and starts an
  /// active session.
  Future<Result<User>> login({required String email, required String password});

  /// Terminates the active session without erasing registered user accounts.
  Future<Result<void>> logout();
}
