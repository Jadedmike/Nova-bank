import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_auth_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeSupabaseAuthDataSource implements SupabaseAuthDataSource {
  RemoteSignUpOutcome? nextSignUpOutcome;
  RemoteAuthUserData? nextSignInUser;
  RemoteAuthUserData? currentUser;
  Object? nextError;

  String? lastSignUpEmail;
  String? lastSignUpUsername;
  String? lastSignInEmail;
  int signOutCalls = 0;

  @override
  Future<RemoteSignUpOutcome> signUp({
    required String email,
    required String password,
    String? username,
  }) async {
    lastSignUpEmail = email;
    lastSignUpUsername = username;
    if (nextError != null) {
      throw nextError!;
    }
    return nextSignUpOutcome!;
  }

  @override
  Future<RemoteAuthUserData> signInWithPassword({
    required String email,
    required String password,
  }) async {
    lastSignInEmail = email;
    if (nextError != null) {
      throw nextError!;
    }
    return nextSignInUser!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls += 1;
    if (nextError != null) {
      throw nextError!;
    }
  }

  @override
  RemoteAuthUserData? getCurrentUser() {
    if (nextError != null) {
      throw nextError!;
    }
    return currentUser;
  }
}

void main() {
  late _FakeSupabaseAuthDataSource fakeDataSource;
  late SupabaseAuthRepository repository;

  setUp(() {
    fakeDataSource = _FakeSupabaseAuthDataSource();
    repository = SupabaseAuthRepository(dataSource: fakeDataSource);
  });

  group('SupabaseAuthRepository', () {
    test(
      'hasRegisteredUsers returns Success(true) without touching datasource',
      () async {
        fakeDataSource.nextError = StateError('Should never be called');

        final result = await repository.hasRegisteredUsers();
        expect(result, const Success<bool>(true));
      },
    );

    test(
      'register maps authenticated signup, normalizes email, and trims optional username',
      () async {
        fakeDataSource.nextSignUpOutcome = const RemoteSignUpAuthenticated(
          RemoteAuthUserData(
            id: 'usr-remote-1',
            email: 'alice@example.com',
            username: 'Alice',
          ),
        );

        final result = await repository.register(
          email: '  Alice@Example.COM  ',
          password: 'secret123',
          username: '  Alice  ',
        );

        expect(fakeDataSource.lastSignUpEmail, 'alice@example.com');
        expect(fakeDataSource.lastSignUpUsername, 'Alice');
        expect(
          result,
          Success<RegistrationResult>(
            RegistrationAuthenticated(
              User(
                id: 'usr-remote-1',
                email: 'alice@example.com',
                username: 'Alice',
              ),
            ),
          ),
        );
      },
    );

    test(
      'register maps confirmation-required signup and omits blank username',
      () async {
        fakeDataSource.nextSignUpOutcome =
            const RemoteSignUpConfirmationRequired(email: 'alice@example.com');

        final result = await repository.register(
          email: 'alice@example.com',
          password: 'secret123',
          username: '   ',
        );

        expect(fakeDataSource.lastSignUpUsername, isNull);
        expect(
          result,
          const Success<RegistrationResult>(
            RegistrationConfirmationRequired(email: 'alice@example.com'),
          ),
        );
      },
    );

    test(
      'register validates email and password before calling datasource',
      () async {
        expect(
          (await repository.register(
            email: 'bad-email',
            password: 'secret123',
          )).failureOrNull,
          const ValidationFailure(field: 'email', code: 'invalid'),
        );
        expect(
          (await repository.register(
            email: 'alice@example.com',
            password: '123',
          )).failureOrNull,
          const ValidationFailure(field: 'password', code: 'too_short'),
        );
        expect(fakeDataSource.lastSignUpEmail, isNull);
      },
    );

    test(
      'login maps success, invalid_credentials, email_not_confirmed, network, and timeout',
      () async {
        fakeDataSource.nextSignInUser = const RemoteAuthUserData(
          id: 'usr-remote-1',
          email: 'alice@example.com',
        );

        final success = await repository.login(
          email: '  ALICE@example.com ',
          password: 'secret123',
        );
        expect(fakeDataSource.lastSignInEmail, 'alice@example.com');
        expect(
          success,
          Success<User>(User(id: 'usr-remote-1', email: 'alice@example.com')),
        );
        expect(success.valueOrNull!.username, isNull);

        fakeDataSource.nextError = const supabase.AuthApiException(
          'Invalid login credentials',
          code: 'invalid_credentials',
        );
        expect(
          (await repository.login(
            email: 'alice@example.com',
            password: 'wrongpassword',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'invalid_credentials'),
        );

        fakeDataSource.nextError = const supabase.AuthApiException(
          'Email not confirmed',
          code: 'email_not_confirmed',
        );
        expect(
          (await repository.login(
            email: 'alice@example.com',
            password: 'secret123',
          )).failureOrNull,
          const UnauthenticatedFailure(code: 'email_not_confirmed'),
        );

        fakeDataSource.nextError = const SocketException('Offline');
        expect(
          (await repository.login(
            email: 'alice@example.com',
            password: 'secret123',
          )).failureOrNull,
          isA<NetworkFailure>(),
        );

        fakeDataSource.nextError = TimeoutException('Timed out');
        expect(
          (await repository.login(
            email: 'alice@example.com',
            password: 'secret123',
          )).failureOrNull,
          isA<TimeoutFailure>(),
        );
      },
    );

    test('getCurrentUser and logout map results and errors cleanly', () async {
      expect(await repository.getCurrentUser(), const Success<User?>(null));

      fakeDataSource.currentUser = const RemoteAuthUserData(
        id: 'usr-remote-1',
        email: 'alice@example.com',
      );
      expect(
        await repository.getCurrentUser(),
        Success<User?>(User(id: 'usr-remote-1', email: 'alice@example.com')),
      );

      expect(await repository.logout(), Result.voidSuccess);
      expect(fakeDataSource.signOutCalls, 1);

      fakeDataSource.nextError = const SocketException('Offline');
      expect((await repository.logout()).failureOrNull, isA<NetworkFailure>());
    });

    test(
      'propagates Dart Error instances instead of swallowing them as authentication failures',
      () async {
        fakeDataSource.nextError = StateError('Unexpected programming bug');

        await expectLater(
          repository.login(email: 'alice@example.com', password: 'secret123'),
          throwsStateError,
        );
        await expectLater(
          repository.register(
            email: 'alice@example.com',
            password: 'secret123',
          ),
          throwsStateError,
        );
        await expectLater(repository.getCurrentUser(), throwsStateError);
        await expectLater(repository.logout(), throwsStateError);
      },
    );

    test(
      'propagates Dart Error instances instead of swallowing them as authentication failures',
      () async {
        fakeDataSource.nextError = StateError('Unexpected programming bug');

        await expectLater(
          repository.login(email: 'alice@example.com', password: 'secret123'),
          throwsStateError,
        );
        await expectLater(
          repository.register(
            email: 'alice@example.com',
            password: 'secret123',
          ),
          throwsStateError,
        );
        await expectLater(repository.getCurrentUser(), throwsStateError);
        await expectLater(repository.logout(), throwsStateError);
      },
    );
  });
}
