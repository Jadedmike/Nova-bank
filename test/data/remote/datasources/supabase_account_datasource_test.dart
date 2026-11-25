import 'dart:convert';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/data/remote/datasources/supabase_account_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _RecordedRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;
  final String body;

  const _RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
    required this.body,
  });
}

class _StubResponse {
  final String body;
  final String contentType;

  const _StubResponse({
    required this.body,
    this.contentType = 'application/json',
  });
}

class _LoopbackSupabaseServer {
  final HttpServer _server;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];
  _StubResponse Function(_RecordedRequest request) handler;

  _LoopbackSupabaseServer._(this._server, this.handler) {
    _server.listen((HttpRequest req) async {
      final body = await utf8.decoder.bind(req).join();
      final headers = <String, String>{};
      req.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });
      final recorded = _RecordedRequest(
        method: req.method,
        uri: req.uri,
        headers: headers,
        body: body,
      );
      requests.add(recorded);
      final stub = handler(recorded);
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set('content-type', stub.contentType);
      req.response.write(stub.body);
      await req.response.close();
    });
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_LoopbackSupabaseServer> start(
    _StubResponse Function(_RecordedRequest request) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _LoopbackSupabaseServer._(server, handler);
  }

  Future<void> close() => _server.close(force: true);
}

class _FakeGoTrueClient implements supabase.GoTrueClient {
  Future<supabase.Session?> Function()? onGetSession;

  @override
  Future<supabase.Session?> getSession() async {
    return onGetSession != null ? await onGetSession!() : null;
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

class _FakeSession implements supabase.Session {
  @override
  final supabase.User user;

  @override
  final bool isExpired;

  _FakeSession(this.user, {this.isExpired = false});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _validRow({
  String id = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  String ownerUserId = '11111111-1111-4111-8111-111111111111',
  String accountNumber = 'NB-12345678',
  Object? currencyCode = 'USD',
  Object? fractionalDigits = 2,
  Object? balanceMinorUnits = 50000,
  Object? status = 'active',
  Object? isPrimary = true,
  Object? createdAt = '2026-11-25T10:00:00.000Z',
  Object? updatedAt = '2026-11-25T10:00:00.000Z',
}) {
  return <String, dynamic>{
    'id': id,
    'owner_user_id': ownerUserId,
    'account_number': accountNumber,
    'currency_code': currencyCode,
    'fractional_digits': fractionalDigits,
    'balance_minor_units': balanceMinorUnits,
    'status': status,
    'is_primary': isPrimary,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };
}

String _fakeJwt({
  required int expSeconds,
  String sub = '11111111-1111-4111-8111-111111111111',
}) {
  final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'));
  final payload = base64Url.encode(
    utf8.encode('{"sub":"$sub","role":"authenticated","exp":$expSeconds}'),
  );
  return '$header.$payload.signature';
}

String _sessionJson({
  required String accessToken,
  required int expiresAtSeconds,
  int expiresIn = 3600,
  String? refreshToken = 'refresh-token-1',
  String userId = '11111111-1111-4111-8111-111111111111',
}) {
  return jsonEncode(<String, dynamic>{
    'access_token': accessToken,
    'token_type': 'bearer',
    'expires_in': expiresIn,
    'expires_at': expiresAtSeconds,
    'refresh_token': ?refreshToken,
    'user': <String, dynamic>{
      'id': userId,
      'aud': 'authenticated',
      'email': 'alice@novabank.test',
      'app_metadata': const <String, dynamic>{},
      'user_metadata': const <String, dynamic>{},
      'created_at': '2026-11-25T10:00:00.000Z',
    },
  });
}

void main() {
  group('RemoteBankAccountRecord.fromJson', () {
    test(
      'parses valid row, all statuses, normalized currency, and int/string balances',
      () {
        for (final entry in <String, BankAccountStatus>{
          'active': BankAccountStatus.active,
          'frozen': BankAccountStatus.frozen,
          'closed': BankAccountStatus.closed,
        }.entries) {
          final record = RemoteBankAccountRecord.fromJson(
            _validRow(
              currencyCode: ' usd ',
              balanceMinorUnits: '9007199254740991',
              status: entry.key,
            ),
          );

          expect(record.currencyCode, 'USD');
          expect(record.fractionalDigits, 2);
          expect(record.balanceMinorUnits, 9007199254740991);
          expect(record.status, entry.value);

          final domain = record.toDomain();
          expect(domain.id, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
          expect(domain.accountNumber, 'NB-12345678');
          expect(domain.balance.minorUnits, 9007199254740991);
          expect(domain.balance.currencyCode, 'USD');
          expect(domain.status, entry.value);
        }

        final zeroBalance = RemoteBankAccountRecord.fromJson(
          _validRow(balanceMinorUnits: 0),
        );
        expect(zeroBalance.balanceMinorUnits, 0);
      },
    );

    test(
      'rejects double, fractional string, negative, and unsafe integer balances',
      () {
        for (final badBalance in <Object?>[
          12.5,
          '12.50',
          -1,
          '-500',
          9007199254740992,
          '9007199254740992',
          'abc',
          null,
        ]) {
          expect(
            () => RemoteBankAccountRecord.fromJson(
              _validRow(balanceMinorUnits: badBalance),
            ),
            throwsFormatException,
            reason: 'balance=$badBalance should throw FormatException',
          );
        }
      },
    );

    test(
      'rejects invalid fractional digits, missing/empty fields, and unsupported status',
      () {
        expect(
          () =>
              RemoteBankAccountRecord.fromJson(_validRow(fractionalDigits: -1)),
          throwsFormatException,
        );
        expect(
          () =>
              RemoteBankAccountRecord.fromJson(_validRow(fractionalDigits: 5)),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(
            _validRow(fractionalDigits: '2'),
          ),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(_validRow(id: '   ')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(_validRow(ownerUserId: '')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(_validRow(accountNumber: '')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(_validRow(status: 'pending')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(_validRow(isPrimary: 'true')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankAccountRecord.fromJson(
            _validRow(createdAt: 'not-a-date'),
          ),
          throwsFormatException,
        );
      },
    );
  });

  group('SupabaseAccountDataSource HTTP & session behavior', () {
    Future<supabase.SupabaseClient> buildClientWithSession({
      required _LoopbackSupabaseServer server,
      required String sessionPayload,
    }) async {
      final client = supabase.SupabaseClient(
        server.baseUrl,
        'sb_publishable_demo_key_123',
        authOptions: const supabase.AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      await client.auth.recoverSession(sessionPayload);
      return client;
    }

    test(
      'getAccounts queries bank_accounts with deterministic ordering and parses empty & non-empty lists',
      () async {
        final futureExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;
        var returnEmpty = false;
        final server = await _LoopbackSupabaseServer.start((req) {
          return _StubResponse(
            body: returnEmpty
                ? '[]'
                : jsonEncode(<Map<String, dynamic>>[_validRow()]),
          );
        });
        addTearDown(server.close);

        final client = await buildClientWithSession(
          server: server,
          sessionPayload: _sessionJson(
            accessToken: 'valid-access-token',
            expiresAtSeconds: futureExpiry,
          ),
        );
        final dataSource = SupabaseAccountDataSource(client: client);

        final accounts = await dataSource.getAccounts();
        expect(accounts, hasLength(1));
        expect(accounts.first.accountNumber, 'NB-12345678');

        final lastReq = server.requests.last;
        expect(lastReq.method, 'GET');
        expect(lastReq.uri.path, '/rest/v1/bank_accounts');
        expect(
          lastReq.uri.queryParameters['order'],
          'is_primary.desc.nullslast,created_at.asc.nullslast,id.asc.nullslast',
        );
        expect(lastReq.headers['authorization'], 'Bearer valid-access-token');

        returnEmpty = true;
        final emptyAccounts = await dataSource.getAccounts();
        expect(emptyAccounts, isEmpty);
      },
    );

    test(
      'getAccountById queries by id and returns record or null when missing',
      () async {
        final futureExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;
        var found = true;
        final server = await _LoopbackSupabaseServer.start((req) {
          if (!found) {
            return const _StubResponse(
              body: 'null',
              contentType: 'application/vnd.pgrst.object+json',
            );
          }
          return _StubResponse(
            body: jsonEncode(_validRow()),
            contentType: 'application/vnd.pgrst.object+json',
          );
        });
        addTearDown(server.close);

        final client = await buildClientWithSession(
          server: server,
          sessionPayload: _sessionJson(
            accessToken: 'valid-access-token',
            expiresAtSeconds: futureExpiry,
          ),
        );
        final dataSource = SupabaseAccountDataSource(client: client);

        final record = await dataSource.getAccountById(
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );
        expect(record, isNotNull);
        expect(record!.id, 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa');
        expect(
          server.requests.last.uri.queryParameters['id'],
          'eq.aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );

        found = false;
        final missing = await dataSource.getAccountById(
          accountId: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
        );
        expect(missing, isNull);
      },
    );

    test(
      'provisionPrimaryAccount calls provision_primary_account RPC with normalized p_currency_code',
      () async {
        final futureExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;
        final server = await _LoopbackSupabaseServer.start((req) {
          return _StubResponse(
            body: jsonEncode(_validRow(balanceMinorUnits: 0)),
          );
        });
        addTearDown(server.close);

        final client = await buildClientWithSession(
          server: server,
          sessionPayload: _sessionJson(
            accessToken: 'valid-access-token',
            expiresAtSeconds: futureExpiry,
          ),
        );
        final dataSource = SupabaseAccountDataSource(client: client);

        final provisioned = await dataSource.provisionPrimaryAccount(
          currencyCode: ' usd ',
        );
        expect(provisioned.balanceMinorUnits, 0);
        expect(provisioned.currencyCode, 'USD');

        final rpcReq = server.requests.last;
        expect(rpcReq.method, 'POST');
        expect(rpcReq.uri.path, '/rest/v1/rpc/provision_primary_account');
        expect(
          jsonDecode(rpcReq.body),
          equals(<String, dynamic>{'p_currency_code': 'USD'}),
        );
      },
    );

    test(
      'expired-but-refreshable session refreshes automatically via GoTrue getSession() before PostgREST call',
      () async {
        // Expiring in 5s falls inside GoTrue's 10s expiryMargin, so session.isExpired is true immediately.
        final nearExpiry =
            DateTime.now()
                .add(const Duration(seconds: 5))
                .millisecondsSinceEpoch ~/
            1000;
        final freshExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;

        final expiringJwt = _fakeJwt(expSeconds: nearExpiry);
        final refreshedJwt = _fakeJwt(expSeconds: freshExpiry);

        var refreshCalls = 0;
        final server = await _LoopbackSupabaseServer.start((req) {
          if (req.uri.path == '/auth/v1/token' &&
              req.uri.queryParameters['grant_type'] == 'password') {
            return _StubResponse(
              body: _sessionJson(
                accessToken: expiringJwt,
                expiresAtSeconds: nearExpiry,
                expiresIn: 5,
                refreshToken: 'refresh-token-1',
              ),
            );
          }
          if (req.uri.path == '/auth/v1/token' &&
              req.uri.queryParameters['grant_type'] == 'refresh_token') {
            refreshCalls += 1;
            return _StubResponse(
              body: _sessionJson(
                accessToken: refreshedJwt,
                expiresAtSeconds: freshExpiry,
                expiresIn: 3600,
                refreshToken: 'refresh-token-2',
              ),
            );
          }
          return _StubResponse(
            body: jsonEncode(<Map<String, dynamic>>[_validRow()]),
          );
        });
        addTearDown(server.close);

        final client = supabase.SupabaseClient(
          server.baseUrl,
          'sb_publishable_demo_key_123',
          authOptions: const supabase.AuthClientOptions(
            autoRefreshToken: false,
          ),
        );
        addTearDown(client.dispose);

        await client.auth.signInWithPassword(
          email: 'alice@novabank.test',
          password: 'password123',
        );
        expect(client.auth.currentSession?.isExpired, isTrue);

        final dataSource = SupabaseAccountDataSource(client: client);
        final accounts = await dataSource.getAccounts();
        expect(accounts, hasLength(1));
        expect(refreshCalls, 1);
        expect(
          server.requests.last.headers['authorization'],
          'Bearer $refreshedJwt',
        );
      },
    );

    test(
      'rejects null session, expired unrefreshable session, empty user id, and propagates refresh failure',
      () async {
        final fakeAuth = _FakeGoTrueClient();
        final dataSource = SupabaseAccountDataSource(
          client: _FakeSupabaseClient(fakeAuth),
        );

        // 1. Null session
        fakeAuth.onGetSession = () async => null;
        await expectLater(
          dataSource.getAccounts(),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

        // 2. Expired session without refresh token (remains expired after getSession)
        const validUser = supabase.User(
          id: '11111111-1111-4111-8111-111111111111',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{},
          aud: 'authenticated',
          createdAt: '2026-11-25T10:00:00.000Z',
        );
        fakeAuth.onGetSession = () async =>
            _FakeSession(validUser, isExpired: true);
        await expectLater(
          dataSource.provisionPrimaryAccount(),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

        // 3. Empty user id
        const blankIdUser = supabase.User(
          id: '   ',
          appMetadata: <String, dynamic>{},
          userMetadata: <String, dynamic>{},
          aud: 'authenticated',
          createdAt: '2026-11-25T10:00:00.000Z',
        );
        fakeAuth.onGetSession = () async =>
            _FakeSession(blankIdUser, isExpired: false);
        await expectLater(
          dataSource.getAccountById(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

        // 4. Refresh failure propagated
        fakeAuth.onGetSession = () async =>
            throw supabase.AuthRetryableFetchException(message: 'Offline');
        await expectLater(
          dataSource.getAccounts(),
          throwsA(isA<supabase.AuthRetryableFetchException>()),
        );
      },
    );
  });
}
