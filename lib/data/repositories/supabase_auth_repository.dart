import '../../core/domain/entities/registration_result.dart';
import '../../core/domain/entities/user.dart';
import '../../core/domain/repositories/auth_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../../core/utils/validators.dart';
import '../remote/datasources/supabase_auth_datasource.dart';
import '../remote/supabase/supabase_error_mapper.dart';

/// Remote [AuthRepository] backed by [SupabaseAuthDataSource].
///
/// Never falls back to Mock Mode, never queries `auth.users`, and never
/// stores passwords or exposes session tokens to the Domain layer.
class SupabaseAuthRepository implements AuthRepository {
  final SupabaseAuthDataSource _dataSource;

  const SupabaseAuthRepository({required SupabaseAuthDataSource dataSource})
    : _dataSource = dataSource;

  @override
  Future<Result<bool>> hasRegisteredUsers() async {
    // Remote mode never queries auth.users or enumerates remote accounts.
    return const Success<bool>(true);
  }

  @override
  Future<Result<User?>> getCurrentUser() async {
    try {
      final remoteUser = await _dataSource.getCurrentUser();
      if (remoteUser == null) {
        return const Success<User?>(null);
      }
      return Success<User?>(_toDomainUser(remoteUser));
    } on Exception catch (error, stackTrace) {
      return Failure<User?>(
        SupabaseErrorMapper.mapAuthError(
          error,
          stackTrace,
          operation: 'get_current_user',
        ),
      );
    }
  }

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) async {
    final emailFailure = _validateEmail(email);
    if (emailFailure != null) {
      return Failure<RegistrationResult>(emailFailure);
    }

    final passwordFailure = _validatePassword(password);
    if (passwordFailure != null) {
      return Failure<RegistrationResult>(passwordFailure);
    }

    final normalizedEmail = Validators.normalizeEmail(email);
    final trimmedUsername = username?.trim();
    final optionalUsername =
        (trimmedUsername != null && trimmedUsername.isNotEmpty)
        ? trimmedUsername
        : null;

    try {
      final outcome = await _dataSource.signUp(
        email: normalizedEmail,
        password: password,
        username: optionalUsername,
      );

      return switch (outcome) {
        RemoteSignUpAuthenticated(:final user) => Success<RegistrationResult>(
          RegistrationAuthenticated(_toDomainUser(user)),
        ),
        RemoteSignUpConfirmationRequired(:final email) =>
          Success<RegistrationResult>(
            RegistrationConfirmationRequired(email: email),
          ),
      };
    } on Exception catch (error, stackTrace) {
      return Failure<RegistrationResult>(
        SupabaseErrorMapper.mapAuthError(
          error,
          stackTrace,
          operation: 'register',
        ),
      );
    }
  }

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) async {
    final emailFailure = _validateEmail(email);
    if (emailFailure != null) {
      return Failure<User>(emailFailure);
    }

    final passwordFailure = _validatePassword(password);
    if (passwordFailure != null) {
      return Failure<User>(passwordFailure);
    }

    final normalizedEmail = Validators.normalizeEmail(email);

    try {
      final remoteUser = await _dataSource.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      return Success<User>(_toDomainUser(remoteUser));
    } on Exception catch (error, stackTrace) {
      return Failure<User>(
        SupabaseErrorMapper.mapAuthError(error, stackTrace, operation: 'login'),
      );
    }
  }

  @override
  Future<Result<void>> logout() async {
    try {
      await _dataSource.signOut();
      return Result.voidSuccess;
    } on Exception catch (error, stackTrace) {
      return Failure<void>(
        SupabaseErrorMapper.mapAuthError(
          error,
          stackTrace,
          operation: 'logout',
        ),
      );
    }
  }

  static User _toDomainUser(RemoteAuthUserData data) {
    return User(id: data.id, email: data.email, username: data.username);
  }

  static ValidationFailure? _validateEmail(String email) {
    final error = Validators.validateEmail(email);
    if (error == null) {
      return null;
    }
    return ValidationFailure(
      field: 'email',
      code: email.trim().isEmpty ? 'empty' : 'invalid',
    );
  }

  static ValidationFailure? _validatePassword(String password) {
    final error = Validators.validatePassword(password);
    if (error == null) {
      return null;
    }
    return ValidationFailure(
      field: 'password',
      code: password.isEmpty ? 'empty' : 'too_short',
    );
  }
}
