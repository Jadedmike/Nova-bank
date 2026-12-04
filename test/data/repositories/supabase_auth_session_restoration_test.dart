import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_auth_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _AsyncFakeSupabaseAuthDataSource implements SupabaseAuthDataSource {
  Future<RemoteAuthUserData?> Function()? onGetCurrentUser;

  @override
  FutureOr<RemoteAuthUserData?> getCurrentUser() {
    if (onGetCurrentUser != null) {
      return onGetCurrentUser!();
    }
    return Future<RemoteAuthUserData?>.value(null);
  }

  @override
  Future<RemoteSignUpOutcome> signUp({
    required String email,
    required String password,
    String? username,
  }) => throw UnimplementedError();

  @override
  Future<RemoteAuthUserData> signInWithPassword({
    required String email,
    required String password,
  }) => throw UnimplementedError();

  @override
  Future<void> signOut() => throw UnimplementedError();
}

void main() {
  group('SupabaseAuthRepository async session restoration (M-1)', () {
    test(
      'returns Success(User) when async session restoration refreshes an expired session',
      () async {
        final dataSource = _AsyncFakeSupabaseAuthDataSource()
          ..onGetCurrentUser = () async => const RemoteAuthUserData(
            id: 'usr-refreshed-1',
            email: 'alice@example.com',
            username: 'Alice',
          );
        final repository = SupabaseAuthRepository(dataSource: dataSource);

        final result = await repository.getCurrentUser();

        expect(result, isA<Success<User?>>());
        final user = (result as Success<User?>).value;
        expect(user, isNotNull);
        expect(user!.id, 'usr-refreshed-1');
        expect(user.email, 'alice@example.com');
        expect(user.username, 'Alice');
      },
    );

    test(
      'returns Success(null) when no session exists or refresh token is unrecoverable',
      () async {
        final dataSource = _AsyncFakeSupabaseAuthDataSource()
          ..onGetCurrentUser = () async => null;
        final repository = SupabaseAuthRepository(dataSource: dataSource);

        final result = await repository.getCurrentUser();

        expect(result, isA<Success<User?>>());
        expect((result as Success<User?>).value, isNull);
      },
    );

    test(
      'maps network and timeout failures during session refresh without misclassifying as logged out',
      () async {
        final dataSource = _AsyncFakeSupabaseAuthDataSource()
          ..onGetCurrentUser = () async =>
              throw supabase.AuthRetryableFetchException(
                message: 'Temporary network outage',
              );
        final repository = SupabaseAuthRepository(dataSource: dataSource);

        final retryableResult = await repository.getCurrentUser();
        expect(retryableResult, isA<Failure<User?>>());
        expect(
          (retryableResult as Failure<User?>).failure,
          isA<NetworkFailure>(),
        );

        dataSource.onGetCurrentUser = () async =>
            throw const SocketException('Offline');
        final socketResult = await repository.getCurrentUser();
        expect(socketResult, isA<Failure<User?>>());
        expect((socketResult as Failure<User?>).failure, isA<NetworkFailure>());

        dataSource.onGetCurrentUser = () async =>
            throw TimeoutException('Refresh timed out');
        final timeoutResult = await repository.getCurrentUser();
        expect(timeoutResult, isA<Failure<User?>>());
        expect(
          (timeoutResult as Failure<User?>).failure,
          isA<TimeoutFailure>().having(
            (f) => f.operation,
            'operation',
            'get_current_user',
          ),
        );
      },
    );
  });
}
