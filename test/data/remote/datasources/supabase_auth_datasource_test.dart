import 'package:bank_systm/data/remote/datasources/supabase_auth_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeGoTrueClient implements supabase.GoTrueClient {
  supabase.AuthResponse? nextSignUpResponse;
  supabase.AuthResponse? nextSignInResponse;
  Object? nextError;
  supabase.Session? sessionToReturn;
  int signOutCalls = 0;

  @override
  supabase.Session? get currentSession => sessionToReturn;

  @override
  Future<supabase.AuthResponse> signUp({
    String? email,
    String? phone,
    required String password,
    String? emailRedirectTo,
    Map<String, dynamic>? data,
    String? captchaToken,
    supabase.OtpChannel channel = supabase.OtpChannel.sms,
  }) async {
    if (nextError != null) {
      throw nextError!;
    }
    return nextSignUpResponse!;
  }

  @override
  Future<supabase.AuthResponse> signInWithPassword({
    String? email,
    String? phone,
    required String password,
    String? captchaToken,
  }) async {
    if (nextError != null) {
      throw nextError!;
    }
    return nextSignInResponse!;
  }

  @override
  Future<void> signOut({
    supabase.SignOutScope scope = supabase.SignOutScope.local,
  }) async {
    signOutCalls += 1;
    if (nextError != null) {
      throw nextError!;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSupabaseClient implements supabase.SupabaseClient {
  @override
  final supabase.GoTrueClient auth;

  _FakeSupabaseClient(this.auth);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

supabase.User _sdkUser({
  String id = 'usr-remote-1',
  String? email = 'alice@example.com',
  Map<String, dynamic>? userMetadata,
  List<supabase.UserIdentity>? identities,
}) {
  return supabase.User(
    id: id,
    appMetadata: const <String, dynamic>{},
    userMetadata: userMetadata,
    aud: 'authenticated',
    email: email,
    createdAt: '2026-11-24T12:00:00.000Z',
    identities: identities,
  );
}

class _FakeSession implements supabase.Session {
  @override
  final supabase.User user;

  @override
  final bool isExpired;

  _FakeSession(this.user, {this.isExpired = false});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

supabase.Session _sdkSession(supabase.User user, {bool isExpired = false}) {
  return _FakeSession(user, isExpired: isExpired);
}

void main() {
  late _FakeGoTrueClient fakeAuth;
  late SupabaseAuthDataSource dataSource;

  setUp(() {
    fakeAuth = _FakeGoTrueClient();
    dataSource = SupabaseAuthDataSource(client: _FakeSupabaseClient(fakeAuth));
  });

  group('SupabaseAuthDataSource', () {
    test('signUp with session returns RemoteSignUpAuthenticated', () async {
      final user = _sdkUser(
        userMetadata: <String, dynamic>{'username': 'Alice'},
      );
      fakeAuth.nextSignUpResponse = supabase.AuthResponse(
        user: user,
        session: _sdkSession(user),
      );

      final outcome = await dataSource.signUp(
        email: 'alice@example.com',
        password: 'secret123',
        username: 'Alice',
      );

      expect(outcome, isA<RemoteSignUpAuthenticated>());
      final authUser = (outcome as RemoteSignUpAuthenticated).user;
      expect(authUser.id, 'usr-remote-1');
      expect(authUser.email, 'alice@example.com');
      expect(authUser.username, 'Alice');
    });

    test(
      'signUp without session returns RemoteSignUpConfirmationRequired',
      () async {
        final user = _sdkUser(
          identities: const <supabase.UserIdentity>[
            supabase.UserIdentity(
              id: 'id-1',
              userId: 'usr-remote-1',
              identityData: <String, dynamic>{},
              identityId: 'id-1',
              provider: 'email',
              createdAt: '2026-11-24T12:00:00.000Z',
              lastSignInAt: '2026-11-24T12:00:00.000Z',
            ),
          ],
        );
        fakeAuth.nextSignUpResponse = supabase.AuthResponse(
          user: user,
          session: null,
        );

        final outcome = await dataSource.signUp(
          email: 'alice@example.com',
          password: 'secret123',
        );

        expect(outcome, isA<RemoteSignUpConfirmationRequired>());
        expect(
          (outcome as RemoteSignUpConfirmationRequired).email,
          'alice@example.com',
        );
      },
    );

    test(
      'signUp with empty identities and no session returns RemoteSignUpConfirmationRequired without duplicate_email enumeration',
      () async {
        final user = _sdkUser(identities: const <supabase.UserIdentity>[]);
        fakeAuth.nextSignUpResponse = supabase.AuthResponse(
          user: user,
          session: null,
        );

        final outcome = await dataSource.signUp(
          email: 'alice@example.com',
          password: 'secret123',
        );

        expect(outcome, isA<RemoteSignUpConfirmationRequired>());
        expect(
          (outcome as RemoteSignUpConfirmationRequired).email,
          'alice@example.com',
        );
      },
    );

    test('signUp with null user throws AuthException', () async {
      fakeAuth.nextSignUpResponse = supabase.AuthResponse(
        user: null,
        session: null,
      );

      await expectLater(
        dataSource.signUp(email: 'alice@example.com', password: 'secret123'),
        throwsA(isA<supabase.AuthException>()),
      );
    });

    test(
      'signInWithPassword succeeds with active session and rejects missing session',
      () async {
        final user = _sdkUser();
        fakeAuth.nextSignInResponse = supabase.AuthResponse(
          user: user,
          session: _sdkSession(user),
        );

        final signedIn = await dataSource.signInWithPassword(
          email: 'alice@example.com',
          password: 'secret123',
        );
        expect(signedIn.id, 'usr-remote-1');
        expect(signedIn.email, 'alice@example.com');
        expect(signedIn.username, isNull);

        fakeAuth.nextSignInResponse = supabase.AuthResponse(
          user: user,
          session: null,
        );
        await expectLater(
          dataSource.signInWithPassword(
            email: 'alice@example.com',
            password: 'secret123',
          ),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );
      },
    );

    test(
      'signOut delegates to auth.signOut and propagates AuthException',
      () async {
        await dataSource.signOut();
        expect(fakeAuth.signOutCalls, 1);

        fakeAuth.nextError = const supabase.AuthApiException(
          'Invalid credentials',
          code: 'invalid_credentials',
        );
        await expectLater(
          dataSource.signInWithPassword(
            email: 'alice@example.com',
            password: 'wrong',
          ),
          throwsA(isA<supabase.AuthApiException>()),
        );
      },
    );

    test(
      'getCurrentUser returns mapped user for valid session and null for missing or expired session',
      () {
        expect(dataSource.getCurrentUser(), isNull);

        final user = _sdkUser();
        fakeAuth.sessionToReturn = _sdkSession(user, isExpired: false);

        final current = dataSource.getCurrentUser();
        expect(current, isNotNull);
        expect(current!.id, 'usr-remote-1');
        expect(current.email, 'alice@example.com');

        fakeAuth.sessionToReturn = _sdkSession(user, isExpired: true);
        expect(dataSource.getCurrentUser(), isNull);
      },
    );

    test(
      '_mapUser rejects empty user id and missing identity attributes without fabricating fallbacks',
      () async {
        final emptyIdUser = _sdkUser(id: '   ');
        fakeAuth.nextSignUpResponse = supabase.AuthResponse(
          user: emptyIdUser,
          session: _sdkSession(emptyIdUser),
        );
        await expectLater(
          dataSource.signUp(email: 'alice@example.com', password: 'secret123'),
          throwsA(isA<supabase.AuthException>()),
        );

        final noIdentityUser = _sdkUser(
          id: 'usr-remote-2',
          email: null,
          userMetadata: const <String, dynamic>{},
        );
        fakeAuth.nextSignUpResponse = supabase.AuthResponse(
          user: noIdentityUser,
          session: _sdkSession(noIdentityUser),
        );
        await expectLater(
          dataSource.signUp(email: 'alice@example.com', password: 'secret123'),
          throwsA(isA<supabase.AuthException>()),
        );
      },
    );

    test('signOut propagates AuthException to repository boundary', () async {
      fakeAuth.nextError = const supabase.AuthApiException(
        'Sign out failed',
        code: 'session_expired',
      );

      await expectLater(
        dataSource.signOut(),
        throwsA(isA<supabase.AuthApiException>()),
      );
    });
  });
}
