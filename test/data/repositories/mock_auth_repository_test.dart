import 'dart:typed_data';

import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/auth_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

class _SpyMockBankingApi implements MockBankingApi {
  final List<String> calls = <String>[];
  String? lastEmail;
  String? lastUsername;
  String? lastPassword;

  Result<bool> hasRegisteredUsersResult = const Success<bool>(false);
  Result<User?> getCurrentUserResult = const Success<User?>(null);
  Result<User> registerResult = Success<User>(
    User(id: 'usr-1', email: 'alice@example.com'),
  );
  Result<User> loginResult = Success<User>(
    User(id: 'usr-1', email: 'alice@example.com'),
  );
  Result<void> logoutResult = Result.voidSuccess;

  @override
  Future<Result<bool>> hasRegisteredUsers() async {
    calls.add('hasRegisteredUsers');
    return hasRegisteredUsersResult;
  }

  @override
  Future<Result<User?>> getCurrentUser() async {
    calls.add('getCurrentUser');
    return getCurrentUserResult;
  }

  @override
  Future<Result<User>> register({
    String? email,
    String? username,
    required String password,
  }) async {
    calls.add('register');
    lastEmail = email;
    lastUsername = username;
    lastPassword = password;
    return registerResult;
  }

  @override
  Future<Result<User>> login({
    String? email,
    String? username,
    required String password,
  }) async {
    calls.add('login');
    lastEmail = email;
    lastUsername = username;
    lastPassword = password;
    return loginResult;
  }

  @override
  Future<Result<void>> logout() async {
    calls.add('logout');
    return logoutResult;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('MockAuthRepository delegation', () {
    late _SpyMockBankingApi spyApi;
    late AuthRepository repository;

    setUp(() {
      spyApi = _SpyMockBankingApi();
      repository = MockAuthRepository(api: spyApi);
    });

    test(
      'forwards hasRegisteredUsers, getCurrentUser, and logout results unchanged',
      () async {
        const expectedHasUsers = Success<bool>(true);
        final expectedUser = Success<User?>(
          User(id: 'usr-42', username: 'Alice'),
        );
        const expectedLogoutFailure = Failure<void>(
          StorageFailure(operation: 'logout'),
        );

        spyApi.hasRegisteredUsersResult = expectedHasUsers;
        spyApi.getCurrentUserResult = expectedUser;
        spyApi.logoutResult = expectedLogoutFailure;

        final hasUsers = await repository.hasRegisteredUsers();
        final currentUser = await repository.getCurrentUser();
        final logout = await repository.logout();

        expect(
          spyApi.calls,
          equals(['hasRegisteredUsers', 'getCurrentUser', 'logout']),
        );
        expect(identical(hasUsers, expectedHasUsers), isTrue);
        expect(identical(currentUser, expectedUser), isTrue);
        expect(identical(logout, expectedLogoutFailure), isTrue);
      },
    );

    test(
      'forwards exact untrimmed register arguments without pre-validation and passes Success/Failure unchanged',
      () async {
        final successResult = Success<User>(
          User(id: 'usr-1', email: 'alice@example.com', username: 'Alice'),
        );
        spyApi.registerResult = successResult;

        final result = await repository.register(
          email: '  Alice@Example.com  ',
          username: '  Alice  ',
          password: '  short ',
        );

        expect(spyApi.calls, equals(['register']));
        expect(spyApi.lastEmail, '  Alice@Example.com  ');
        expect(spyApi.lastUsername, '  Alice  ');
        expect(spyApi.lastPassword, '  short ');
        expect(
          result,
          Success<RegistrationResult>(
            RegistrationAuthenticated(successResult.value),
          ),
        );

        const failureResult = Failure<User>(
          ValidationFailure(field: 'email', code: 'empty'),
        );
        spyApi.registerResult = failureResult;

        final failed = await repository.register(email: '', password: '');
        expect(spyApi.calls, equals(['register', 'register']));
        expect(spyApi.lastEmail, '');
        expect(spyApi.lastUsername, isNull);
        expect(spyApi.lastPassword, '');
        expect(
          failed,
          const Failure<RegistrationResult>(
            ValidationFailure(field: 'email', code: 'empty'),
          ),
        );
      },
    );

    test(
      'forwards exact untrimmed login arguments without pre-validation and passes Success/Failure unchanged',
      () async {
        final successResult = Success<User>(
          User(id: 'usr-1', email: 'alice@example.com'),
        );
        spyApi.loginResult = successResult;

        final result = await repository.login(
          email: '  aLiCe@example.com ',
          password: 'secret123',
        );

        expect(spyApi.calls, equals(['login']));
        expect(spyApi.lastEmail, '  aLiCe@example.com ');
        expect(spyApi.lastPassword, 'secret123');
        expect(identical(result, successResult), isTrue);

        const failureResult = Failure<User>(
          UnauthenticatedFailure(code: 'invalid_credentials'),
        );
        spyApi.loginResult = failureResult;

        final failed = await repository.login(email: '   ', password: '12');
        expect(spyApi.calls, equals(['login', 'login']));
        expect(spyApi.lastEmail, '   ');
        expect(spyApi.lastPassword, '12');
        expect(identical(failed, failureResult), isTrue);
      },
    );
  });

  group('MockAuthRepository integration with real MockBankingApi', () {
    const boxName = 'mock_auth_repository_test_box';
    late Box<Map> box;
    late MockBankStore store;
    late MockBankingApi api;
    late AuthRepository repository;

    setUp(() async {
      await Hive.close();
      box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
      final config = MockBankConfig(
        currencyCode: 'USD',
        initialUserBalance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
        demoRecipientAccountId: 'NB-100001',
        demoRecipientInitialBalance: Money.fromMinorUnits(
          100000,
          currencyCode: 'USD',
        ),
      );
      store = MockBankStore(box: box, config: config);
      var accountSeq = 200001;
      var entitySeq = 0;
      api = MockBankingApi(
        store: store,
        clock: () => DateTime.utc(2026, 11, 19, 12, 0),
        accountIdGenerator: () => 'NB-${accountSeq++}',
        idGenerator: (prefix) => '$prefix-${++entitySeq}',
      );
      await api.initialize();
      repository = MockAuthRepository(api: api);
    });

    tearDown(() async {
      if (Hive.isBoxOpen(boxName)) {
        await box.clear();
        await box.close();
      }
      await Hive.close();
    });

    test(
      'executes full registration, duplicate rejection, logout, and login lifecycle',
      () async {
        // 1. hasRegisteredUsers() initially returns false.
        expect(
          await repository.hasRegisteredUsers(),
          const Success<bool>(false),
        );
        expect(await repository.getCurrentUser(), const Success<User?>(null));

        // 2. register() creates a user and returns RegistrationAuthenticated.
        final registerResult = await repository.register(
          email: 'Alice@example.com',
          username: 'Alice',
          password: 'secret123',
        );
        expect(registerResult, isA<Success<RegistrationResult>>());
        expect(registerResult.valueOrNull, isA<RegistrationAuthenticated>());
        final alice =
            (registerResult.valueOrNull! as RegistrationAuthenticated).user;
        expect(alice.email, 'Alice@example.com');
        expect(alice.username, 'Alice');

        // 3. getCurrentUser() returns the authenticated user.
        expect(await repository.getCurrentUser(), Success<User?>(alice));
        expect(
          await repository.hasRegisteredUsers(),
          const Success<bool>(true),
        );

        // 4. Duplicate registration returns the expected ConflictFailure.
        final duplicateResult = await repository.register(
          email: '  alice@example.com ',
          password: 'anotherPassword',
        );
        expect(
          duplicateResult.failureOrNull,
          const ConflictFailure(resource: 'user', code: 'duplicate_email'),
        );

        // 5. logout() clears the active session.
        final logoutResult = await repository.logout();
        expect(logoutResult, Result.voidSuccess);

        // 6. hasRegisteredUsers() remains true after logout.
        expect(
          await repository.hasRegisteredUsers(),
          const Success<bool>(true),
        );

        // 7. getCurrentUser() returns null after logout.
        expect(await repository.getCurrentUser(), const Success<User?>(null));

        // 8. Valid login succeeds.
        final loginResult = await repository.login(
          email: ' alice@example.com ',
          password: 'secret123',
        );
        expect(loginResult, Success<User>(alice));
        expect(await repository.getCurrentUser(), Success<User?>(alice));

        // 9. Invalid login returns the expected UnauthenticatedFailure.
        final invalidLogin = await repository.login(
          email: 'alice@example.com',
          password: 'wrongPassword',
        );
        expect(
          invalidLogin.failureOrNull,
          const UnauthenticatedFailure(code: 'invalid_credentials'),
        );
      },
    );
  });
}
