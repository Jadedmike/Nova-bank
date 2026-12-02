import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bank_systm/data/remote/datasources/supabase_auth_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeGoTrueClient implements supabase.GoTrueClient {
  supabase.AuthResponse? nextSignUpResponse;
  supabase.AuthResponse? nextSignInResponse;
  Object? nextError;
  Object? nextGetSessionError;
  supabase.Session? sessionToReturn;
  int getSessionCalls = 0;
  int signOutCalls = 0;
  final StreamController<supabase.AuthState> authStateController =
      StreamController<supabase.AuthState>.broadcast();

  @override
  Stream<supabase.AuthState> get onAuthStateChange =>
      authStateController.stream;

  @override
  supabase.Session? get currentSession => sessionToReturn;

  @override
  Future<supabase.Session?> getSession() async {
    getSessionCalls += 1;
    if (nextGetSessionError != null) {
      throw nextGetSessionError!;
    }
    return sessionToReturn;
  }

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
  Future<void> dispose() => authStateController.close();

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

  tearDown(() async {
    await fakeAuth.dispose();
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
      'getCurrentUser delegates to auth.getSession and returns mapped user or null for missing/expired session',
      () async {
        expect(await dataSource.getCurrentUser(), isNull);
        expect(fakeAuth.getSessionCalls, 1);

        final user = _sdkUser();
        fakeAuth.sessionToReturn = _sdkSession(user, isExpired: false);

        final current = await dataSource.getCurrentUser();
        expect(current, isNotNull);
        expect(current!.id, 'usr-remote-1');
        expect(current.email, 'alice@example.com');
        expect(fakeAuth.getSessionCalls, 2);

        fakeAuth.sessionToReturn = _sdkSession(user, isExpired: true);
        expect(await dataSource.getCurrentUser(), isNull);
        expect(fakeAuth.getSessionCalls, 3);
      },
    );

    test(
      'getCurrentUser returns null only for explicit unrecoverable session/refresh errors and propagates 404, 408, API-key, 429, 5xx, network, and timeout errors',
      () async {
        for (final error in <Object>[
          supabase.AuthSessionMissingException(),
          supabase.AuthInvalidJwtException('Malformed JWT'),
          const supabase.AuthApiException(
            'Refresh token not found',
            statusCode: '400',
            code: 'refresh_token_not_found',
          ),
          const supabase.AuthApiException(
            'Refresh token already used',
            statusCode: '400',
            code: 'refresh_token_already_used',
          ),
          const supabase.AuthApiException(
            'Invalid refresh token',
            statusCode: '400',
            code: 'invalid_refresh_token',
          ),
          const supabase.AuthApiException(
            'Invalid grant',
            statusCode: '400',
            code: 'invalid_grant',
          ),
          const supabase.AuthApiException(
            'Session expired',
            statusCode: '401',
            code: 'session_expired',
          ),
          const supabase.AuthApiException(
            'Session not found',
            statusCode: '403',
            code: 'session_not_found',
          ),
          const supabase.AuthApiException(
            'Bad JWT',
            statusCode: '401',
            code: 'bad_jwt',
          ),
          const supabase.AuthApiException(
            'Invalid refresh token format',
            statusCode: '400',
            code: 'validation_failed',
          ),
        ]) {
          fakeAuth.nextGetSessionError = error;
          expect(await dataSource.getCurrentUser(), isNull);
        }

        // Unrelated validation_failed, 404, 408, API-key/config 401/403, 429,
        // and 5xx errors must NOT be swallowed as logged out.
        for (final propagatingApiError in <supabase.AuthApiException>[
          const supabase.AuthApiException(
            'Missing required request parameter',
            statusCode: '400',
            code: 'validation_failed',
          ),
          const supabase.AuthApiException(
            'Auth endpoint not found',
            statusCode: '404',
            code: 'not_found',
          ),
          const supabase.AuthApiException(
            'Request timeout',
            statusCode: '408',
            code: 'request_timeout',
          ),
          const supabase.AuthApiException(
            'Invalid API key',
            statusCode: '401',
            code: 'invalid_api_key',
          ),
          const supabase.AuthApiException(
            'No authorization header / API key',
            statusCode: '403',
            code: 'no_authorization',
          ),
          const supabase.AuthApiException(
            'Too many refresh requests',
            statusCode: '429',
            code: 'over_request_rate_limit',
          ),
          const supabase.AuthApiException(
            'Internal server error',
            statusCode: '500',
            code: 'internal_error',
          ),
        ]) {
          fakeAuth.nextGetSessionError = propagatingApiError;
          await expectLater(
            () => dataSource.getCurrentUser(),
            throwsA(same(propagatingApiError)),
          );
        }

        // Network and timeout errors must NOT be swallowed as logged out.
        fakeAuth.nextGetSessionError = supabase.AuthRetryableFetchException(
          message: 'Network unavailable',
        );
        await expectLater(
          () => dataSource.getCurrentUser(),
          throwsA(isA<supabase.AuthRetryableFetchException>()),
        );

        fakeAuth.nextGetSessionError = const SocketException('Offline');
        await expectLater(
          () => dataSource.getCurrentUser(),
          throwsA(isA<SocketException>()),
        );

        fakeAuth.nextGetSessionError = TimeoutException('Refresh timed out');
        await expectLater(
          () => dataSource.getCurrentUser(),
          throwsA(isA<TimeoutException>()),
        );
      },
    );

    test(
      'M-1: real SupabaseClient refreshes an expired-but-refreshable persisted session via getCurrentUser()',
      () async {
        var refreshRequests = 0;
        final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
        addTearDown(() => server.close(force: true));

        String jwtWithExp(int expSeconds) {
          final header = base64Url
              .encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'))
              .replaceAll('=', '');
          final payload = base64Url
              .encode(
                utf8.encode(
                  '{"sub":"11111111-1111-4111-8111-111111111111","exp":$expSeconds}',
                ),
              )
              .replaceAll('=', '');
          return '$header.$payload.sig';
        }

        final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        final refreshedExpiresAt = nowSeconds + 3600;
        final refreshedPayload = <String, dynamic>{
          'access_token': jwtWithExp(refreshedExpiresAt),
          'token_type': 'bearer',
          'expires_in': 3600,
          'expires_at': refreshedExpiresAt,
          'refresh_token': 'refreshed-refresh-token',
          'user': <String, dynamic>{
            'id': '11111111-1111-4111-8111-111111111111',
            'aud': 'authenticated',
            'role': 'authenticated',
            'email': 'alice@example.com',
            'app_metadata': <String, dynamic>{},
            'user_metadata': <String, dynamic>{'username': 'Alice'},
            'created_at': '2026-11-24T12:00:00.000Z',
          },
        };

        unawaited(
          server.forEach((HttpRequest request) async {
            if (request.uri.path == '/auth/v1/token' &&
                request.uri.queryParameters['grant_type'] == 'password') {
              // Return an already-expired session with a valid refresh token
              // so currentSession is seeded as expired without triggering an
              // eager refresh before getCurrentUser() is invoked.
              request.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(
                  jsonEncode(<String, dynamic>{
                    'access_token': jwtWithExp(nowSeconds - 600),
                    'token_type': 'bearer',
                    'expires_in': 3600,
                    'expires_at': nowSeconds - 600,
                    'refresh_token': 'valid-persisted-refresh-token',
                    'user': <String, dynamic>{
                      'id': '11111111-1111-4111-8111-111111111111',
                      'aud': 'authenticated',
                      'role': 'authenticated',
                      'email': 'alice@example.com',
                      'app_metadata': <String, dynamic>{},
                      'user_metadata': <String, dynamic>{'username': 'Alice'},
                      'created_at': '2026-11-24T12:00:00.000Z',
                    },
                  }),
                );
              await request.response.close();
              return;
            }
            if (request.uri.path == '/auth/v1/token' &&
                request.uri.queryParameters['grant_type'] == 'refresh_token') {
              refreshRequests += 1;
              request.response
                ..statusCode = HttpStatus.ok
                ..headers.contentType = ContentType.json
                ..write(jsonEncode(refreshedPayload));
              await request.response.close();
              return;
            }
            request.response.statusCode = HttpStatus.notFound;
            await request.response.close();
          }),
        );

        final client = supabase.SupabaseClient(
          'http://127.0.0.1:${server.port}',
          'test-publishable-key',
          authOptions: const supabase.AuthClientOptions(
            autoRefreshToken: false,
          ),
        );
        addTearDown(client.dispose);

        await client.auth.signInWithPassword(
          email: 'alice@example.com',
          password: 'secret123',
        );
        expect(refreshRequests, 0);
        expect(client.auth.currentSession, isNotNull);
        expect(client.auth.currentSession!.isExpired, isTrue);

        final realDataSource = SupabaseAuthDataSource(client: client);
        final restored = await realDataSource.getCurrentUser();

        expect(refreshRequests, 1);
        expect(restored, isNotNull);
        expect(restored!.id, '11111111-1111-4111-8111-111111111111');
        expect(restored.email, 'alice@example.com');
        expect(restored.username, 'Alice');
        expect(client.auth.currentSession!.isExpired, isFalse);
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

    test(
      'authStateChanges maps Supabase AuthChangeEvents to sanitized RemoteAuthSessionEvents and absorbs stream errors',
      () async {
        final activeUser = _sdkUser();
        final activeSession = _sdkSession(activeUser);
        final expiredSession = _sdkSession(activeUser, isExpired: true);
        final emitted = <RemoteAuthSessionEvent>[];

        final sub = dataSource.authStateChanges.listen(emitted.add);
        addTearDown(() async {
          await sub.cancel();
          await fakeAuth.authStateController.close();
        });

        fakeAuth.authStateController.add(
          supabase.AuthState(supabase.AuthChangeEvent.initialSession, null),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(supabase.AuthChangeEvent.signedIn, activeSession),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(supabase.AuthChangeEvent.signedIn, expiredSession),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.tokenRefreshed,
            activeSession,
          ),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.tokenRefreshed,
            expiredSession,
          ),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.passwordRecovery,
            activeSession,
          ),
        );
        fakeAuth.authStateController.add(
          supabase.AuthState(
            supabase.AuthChangeEvent.userUpdated,
            activeSession,
          ),
        );
        fakeAuth.authStateController.addError(
          const supabase.AuthApiException(
            'transient refresh failure',
            code: 'network_failure',
          ),
        );
        fakeAuth.authStateController.add(
          const supabase.AuthState(supabase.AuthChangeEvent.signedOut, null),
        );

        await pumpEventQueue();

        expect(emitted, <RemoteAuthSessionEvent>[
          RemoteAuthSessionEvent.initialSession,
          RemoteAuthSessionEvent.signedIn,
          RemoteAuthSessionEvent.other,
          RemoteAuthSessionEvent.tokenRefreshed,
          RemoteAuthSessionEvent.signedOut,
          RemoteAuthSessionEvent.other,
          RemoteAuthSessionEvent.other,
          RemoteAuthSessionEvent.signedOut,
        ]);
      },
    );
  });
}
