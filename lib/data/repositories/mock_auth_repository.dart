import '../../core/domain/entities/registration_result.dart';
import '../../core/domain/entities/user.dart';
import '../../core/domain/repositories/auth_repository.dart';
import '../../core/errors/result.dart';
import '../mock_backend/mock_banking_api.dart';

/// Concrete [AuthRepository] backed by [MockBankingApi].
///
/// Acts as a pure pass-through adapter to the mock backend without duplicating
/// credential validation, password hashing, session state management, or
/// storage access. Application startup remains responsible for awaiting
/// [MockBankingApi.initialize] before invoking repository operations.
class MockAuthRepository implements AuthRepository {
  final MockBankingApi _api;

  /// Creates a [MockAuthRepository] delegating all operations to [api].
  const MockAuthRepository({required MockBankingApi api}) : _api = api;

  @override
  Future<Result<bool>> hasRegisteredUsers() {
    return _api.hasRegisteredUsers();
  }

  @override
  Future<Result<User?>> getCurrentUser() {
    return _api.getCurrentUser();
  }

  @override
  Future<Result<RegistrationResult>> register({
    required String email,
    required String password,
    String? username,
  }) async {
    final result = await _api.register(
      email: email,
      username: username,
      password: password,
    );
    return switch (result) {
      Success<User>(:final value) => Success<RegistrationResult>(
        RegistrationAuthenticated(value),
      ),
      Failure<User>(:final failure) => Failure<RegistrationResult>(failure),
    };
  }

  @override
  Future<Result<User>> login({
    required String email,
    required String password,
  }) {
    return _api.login(email: email, password: password);
  }

  @override
  Future<Result<void>> logout() {
    return _api.logout();
  }
}
