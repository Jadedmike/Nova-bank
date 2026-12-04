import 'dart:convert';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/data/remote/datasources/supabase_transaction_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _RecordedRequest {
  final String method;
  final Uri uri;
  final Map<String, String> headers;

  const _RecordedRequest({
    required this.method,
    required this.uri,
    required this.headers,
  });
}

class _StubResponse {
  final String body;

  const _StubResponse({required this.body});
}

class _LoopbackSupabaseServer {
  final HttpServer _server;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];
  _StubResponse Function(_RecordedRequest request) handler;

  _LoopbackSupabaseServer._(this._server, this.handler) {
    _server.listen((HttpRequest req) async {
      await req.drain<void>();
      final headers = <String, String>{};
      req.headers.forEach((name, values) {
        headers[name.toLowerCase()] = values.join(', ');
      });
      final recorded = _RecordedRequest(
        method: req.method,
        uri: req.uri,
        headers: headers,
      );
      requests.add(recorded);
      final stub = handler(recorded);
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set('content-type', 'application/json');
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

Map<String, dynamic> _txRow({
  String id = '10000000-0000-4000-8000-000000000001',
  String accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  Object? type = 'deposit',
  Object? amountMinorUnits = 5000,
  Object? currencyCode = 'USD',
  Object? fractionalDigits = 2,
  Object? description = 'Initial deposit',
  Object? status = 'completed',
  Object? transferId,
  Object? createdAt = '2026-11-25T10:00:00.000Z',
}) {
  return <String, dynamic>{
    'id': id,
    'account_id': accountId,
    'type': type,
    'amount_minor_units': amountMinorUnits,
    'currency_code': currencyCode,
    'fractional_digits': fractionalDigits,
    'description': description,
    'status': status,
    'transfer_id': transferId,
    'created_at': createdAt,
  };
}

void main() {
  group('RemoteBankTransactionRecord.fromJson', () {
    test(
      'parses all supported transaction types, nullable fields, normalized currency, and int/string amounts',
      () {
        final cases =
            <
              ({
                String rawType,
                BankTransactionType expectedType,
                String? transferId,
                String? description,
                Object amount,
                int expectedMinorUnits,
              })
            >[
              (
                rawType: 'deposit',
                expectedType: BankTransactionType.deposit,
                transferId: null,
                description: null,
                amount: 1,
                expectedMinorUnits: 1,
              ),
              (
                rawType: 'withdrawal',
                expectedType: BankTransactionType.withdrawal,
                transferId: null,
                description: 'ATM',
                amount: '9007199254740991',
                expectedMinorUnits: 9007199254740991,
              ),
              (
                rawType: 'transfer_debit',
                expectedType: BankTransactionType.transferDebit,
                transferId: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
                description: 'Transfer to NB-200002',
                amount: 2500,
                expectedMinorUnits: 2500,
              ),
              (
                rawType: 'transfer_credit',
                expectedType: BankTransactionType.transferCredit,
                transferId: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
                description: 'Transfer from NB-100001',
                amount: '7500',
                expectedMinorUnits: 7500,
              ),
            ];

        for (final c in cases) {
          final record = RemoteBankTransactionRecord.fromJson(
            _txRow(
              type: c.rawType,
              amountMinorUnits: c.amount,
              currencyCode: ' usd ',
              description: c.description,
              transferId: c.transferId,
            ),
          );
          expect(record.type, c.expectedType);
          expect(record.amountMinorUnits, c.expectedMinorUnits);
          expect(record.currencyCode, 'USD');
          expect(record.description, c.description);
          expect(record.transferId, c.transferId);

          final domain = record.toDomain();
          expect(domain.type, c.expectedType);
          expect(domain.amount.minorUnits, c.expectedMinorUnits);
          expect(domain.amount.currencyCode, 'USD');
          expect(domain.description, c.description);
        }
      },
    );

    test(
      'rejects zero, negative, double, fractional string, and unsafe amounts',
      () {
        for (final badAmount in <Object?>[
          0,
          '0',
          -100,
          '-100',
          12.5,
          '12.50',
          9007199254740992,
          '9007199254740992',
          null,
        ]) {
          expect(
            () => RemoteBankTransactionRecord.fromJson(
              _txRow(amountMinorUnits: badAmount),
            ),
            throwsFormatException,
            reason: 'amount=$badAmount should throw FormatException',
          );
        }
      },
    );

    test(
      'rejects malformed fields, unsupported enums, invalid timestamps, and inconsistent transfer_id',
      () {
        expect(
          () => RemoteBankTransactionRecord.fromJson(_txRow(id: '')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(_txRow(accountId: '   ')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(_txRow(type: 'refund')),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(_txRow(status: 'pending')),
          throwsFormatException,
        );
        expect(
          () =>
              RemoteBankTransactionRecord.fromJson(_txRow(fractionalDigits: 5)),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(
            _txRow(createdAt: 'not-a-timestamp'),
          ),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(
            _txRow(type: 'transfer_debit', transferId: null),
          ),
          throwsFormatException,
        );
        expect(
          () => RemoteBankTransactionRecord.fromJson(
            _txRow(
              type: 'deposit',
              transferId: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
            ),
          ),
          throwsFormatException,
        );
      },
    );
  });

  group('SupabaseTransactionDataSource HTTP, pagination & session behavior', () {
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
      'paginates deterministically across same-timestamp records with keyset cursor and no duplicates/skips',
      () async {
        final futureExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;
        const accountUuid = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';

        // 4 ordered records: two share identical timestamp 10:02:00Z.
        final allRows = <Map<String, dynamic>>[
          _txRow(
            id: '44444444-4444-4444-8444-444444444444',
            createdAt: '2026-11-25T10:03:00.000Z',
          ),
          _txRow(
            id: '33333333-3333-4333-8333-333333333333',
            createdAt: '2026-11-25T10:02:00.000Z',
          ),
          _txRow(
            id: '22222222-2222-4222-8222-222222222222',
            createdAt: '2026-11-25T10:02:00.000Z',
          ),
          _txRow(
            id: '11111111-1111-4111-8111-111111111111',
            createdAt: '2026-11-25T10:01:00.000Z',
          ),
        ];

        var callIndex = 0;
        final server = await _LoopbackSupabaseServer.start((req) {
          callIndex += 1;
          if (callIndex == 1) {
            // Page 1 (limit=2 => server receives limit=3, returns 3 rows)
            return _StubResponse(body: jsonEncode(allRows.sublist(0, 3)));
          }
          if (callIndex == 2) {
            // Page 2 (limit=2 => server receives limit=3, returns final 2 rows)
            return _StubResponse(body: jsonEncode(allRows.sublist(2, 4)));
          }
          return const _StubResponse(body: '[]');
        });
        addTearDown(server.close);

        final client = await buildClientWithSession(
          server: server,
          sessionPayload: _sessionJson(
            accessToken: 'valid-access-token',
            expiresAtSeconds: futureExpiry,
          ),
        );
        final dataSource = SupabaseTransactionDataSource(client: client);

        // Page 1
        final page1 = await dataSource.getTransactionsPage(
          accountId: accountUuid,
          limit: 2,
        );
        expect(page1.records, hasLength(2));
        expect(page1.hasMore, isTrue);
        expect(page1.nextCursor?.id, '33333333-3333-4333-8333-333333333333');

        final req1 = server.requests[0];
        expect(req1.uri.path, '/rest/v1/transactions');
        expect(req1.uri.queryParameters['account_id'], 'eq.$accountUuid');
        expect(
          req1.uri.queryParameters['order'],
          'created_at.desc.nullslast,id.desc.nullslast',
        );
        expect(req1.uri.queryParameters['limit'], '3');
        expect(req1.uri.queryParameters.containsKey('or'), isFalse);

        // Page 2 using page1.nextCursor
        final page2 = await dataSource.getTransactionsPage(
          accountId: accountUuid,
          limit: 2,
          cursor: page1.nextCursor,
        );
        expect(page2.records, hasLength(2));
        expect(page2.hasMore, isFalse);
        expect(page2.nextCursor, isNull);

        final req2 = server.requests[1];
        expect(
          req2.uri.queryParameters['or'],
          '(created_at.lt.2026-11-25T10:02:00.000Z,'
          'and(created_at.eq.2026-11-25T10:02:00.000Z,'
          'id.lt.33333333-3333-4333-8333-333333333333))',
        );

        final combinedIds = <String>[
          ...page1.records.map((r) => r.id),
          ...page2.records.map((r) => r.id),
        ];
        expect(
          combinedIds,
          equals(<String>[
            '44444444-4444-4444-8444-444444444444',
            '33333333-3333-4333-8333-333333333333',
            '22222222-2222-4222-8222-222222222222',
            '11111111-1111-4111-8111-111111111111',
          ]),
        );

        // Empty page
        final empty = await dataSource.getTransactionsPage(
          accountId: accountUuid,
          limit: 2,
        );
        expect(empty.records, isEmpty);
        expect(empty.hasMore, isFalse);
        expect(empty.nextCursor, isNull);
      },
    );

    test(
      'rejects non-UUID cursor.id to prevent PostgREST filter injection and rejects invalid limits',
      () async {
        final futureExpiry =
            DateTime.now()
                .add(const Duration(hours: 1))
                .millisecondsSinceEpoch ~/
            1000;
        final server = await _LoopbackSupabaseServer.start(
          (_) => const _StubResponse(body: '[]'),
        );
        addTearDown(server.close);

        final client = await buildClientWithSession(
          server: server,
          sessionPayload: _sessionJson(
            accessToken: 'valid-access-token',
            expiresAtSeconds: futureExpiry,
          ),
        );
        final dataSource = SupabaseTransactionDataSource(client: client);

        await expectLater(
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            cursor: TransactionCursor(
              createdAt: DateTime.utc(2026, 11, 25, 10, 0),
              id: 'bad),id.neq.0',
            ),
          ),
          throwsFormatException,
        );
        await expectLater(
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            limit: 0,
          ),
          throwsFormatException,
        );
        expect(server.requests, isEmpty);
      },
    );

    test(
      'expired-but-refreshable session refreshes via GoTrue getSession() before PostgREST query',
      () async {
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
            body: jsonEncode(<Map<String, dynamic>>[_txRow()]),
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

        final dataSource = SupabaseTransactionDataSource(client: client);
        final page = await dataSource.getTransactionsPage(
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );
        expect(page.records, hasLength(1));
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
        final dataSource = SupabaseTransactionDataSource(
          client: _FakeSupabaseClient(fakeAuth),
        );

        fakeAuth.onGetSession = () async => null;
        await expectLater(
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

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
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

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
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
          throwsA(isA<supabase.AuthSessionMissingException>()),
        );

        fakeAuth.onGetSession = () async =>
            throw supabase.AuthRetryableFetchException(message: 'Offline');
        await expectLater(
          dataSource.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          ),
          throwsA(isA<supabase.AuthRetryableFetchException>()),
        );
      },
    );
  });
}
