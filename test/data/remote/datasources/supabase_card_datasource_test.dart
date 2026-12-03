import 'dart:convert';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/data/remote/datasources/supabase_card_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _RecordedRequest {
  final String method;
  final Uri uri;
  final String body;

  const _RecordedRequest({
    required this.method,
    required this.uri,
    required this.body,
  });
}

class _LoopbackSupabaseServer {
  final HttpServer _server;
  final List<_RecordedRequest> requests = <_RecordedRequest>[];
  String Function(_RecordedRequest request) handler;

  _LoopbackSupabaseServer._(this._server, this.handler) {
    _server.listen((HttpRequest req) async {
      final body = await utf8.decoder.bind(req).join();
      final recorded = _RecordedRequest(
        method: req.method,
        uri: req.uri,
        body: body,
      );
      requests.add(recorded);
      final responseBody = handler(recorded);
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set('content-type', 'application/json');
      req.response.write(responseBody);
      await req.response.close();
    });
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_LoopbackSupabaseServer> start(
    String Function(_RecordedRequest request) handler,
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

class _FakeSession implements supabase.Session {
  @override
  final bool isExpired;

  _FakeSession({this.isExpired = false});

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DelegatedSupabaseClient implements supabase.SupabaseClient {
  final supabase.SupabaseClient _real;

  @override
  final supabase.GoTrueClient auth;

  _DelegatedSupabaseClient(this._real, this.auth);

  @override
  supabase.SupabaseQueryBuilder from(String table) => _real.from(table);

  @override
  supabase.PostgrestFilterBuilder<T> rpc<T>(
    String fn, {
    Map<String, dynamic>? params,
    dynamic get = false,
  }) {
    return _real.rpc<T>(fn, params: params, get: get);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _validCardRow({
  String id = '3c3864a9-4cf2-4042-81e0-082695c3a118',
  String ownerUserId = '82625459-dfe7-4667-8741-9191e129ff89',
  String accountId = '795cabaa-6e00-419e-a748-243cd5c37a8f',
  Object? cardKind = 'default',
  Object? cardholderName,
  Object? displayNumber = 'NV-DEMO-9238-8955',
  Object? last4 = '8955',
  Object? expiryMonth = 12,
  Object? expiryYear = 2030,
  Object? status = 'active',
  Object? createdAt = '2026-12-03T00:30:00.000Z',
  Object? updatedAt = '2026-12-03T00:30:00.000Z',
}) {
  return <String, dynamic>{
    'id': id,
    'owner_user_id': ownerUserId,
    'account_id': accountId,
    'card_kind': cardKind,
    'cardholder_name': cardholderName,
    'display_number': displayNumber,
    'last4': last4,
    'expiry_month': expiryMonth,
    'expiry_year': expiryYear,
    'status': status,
    'created_at': createdAt,
    'updated_at': updatedAt,
  };
}

void main() {
  group('RemoteVirtualCardRecord.fromJson', () {
    test('parses valid default and custom rows strictly without CVV', () {
      final defaultDto = RemoteVirtualCardRecord.fromJson(_validCardRow());
      final defaultCard = defaultDto.toDomain();
      expect(defaultCard.kind, VirtualCardKind.defaultCard);
      expect(defaultCard.cardholderName, isNull);
      expect(defaultCard.displayNumber, 'NV-DEMO-9238-8955');
      expect(defaultCard.last4, '8955');
      expect(defaultCard.status, VirtualCardStatus.active);

      final customDto = RemoteVirtualCardRecord.fromJson(
        _validCardRow(
          cardKind: 'custom',
          cardholderName: 'Alice Nova',
          status: 'frozen',
        ),
      );
      final customCard = customDto.toDomain();
      expect(customCard.kind, VirtualCardKind.custom);
      expect(customCard.cardholderName, 'Alice Nova');
      expect(customCard.status, VirtualCardStatus.frozen);
    });

    test('rejects missing fields, unknown enums, and domain violations', () {
      final invalidPayloads = <Map<String, dynamic>>[
        _validCardRow()..remove('id'),
        _validCardRow(cardKind: 'platinum'),
        _validCardRow(status: 'suspended'),
        _validCardRow(cardKind: 'default', cardholderName: 'Should Fail'),
        _validCardRow(cardKind: 'custom', cardholderName: null),
        _validCardRow(displayNumber: '4111111111111111', last4: '1111'),
        _validCardRow(last4: '0000'),
        _validCardRow(expiryMonth: '12'),
        _validCardRow(expiryYear: 2020),
        _validCardRow(createdAt: 'not-a-timestamp'),
      ];

      for (final payload in invalidPayloads) {
        expect(
          () => RemoteVirtualCardRecord.fromJson(payload),
          throwsFormatException,
        );
      }
    });
  });

  group('SupabaseCardDataSource', () {
    test('enforces active authenticated session before any call', () async {
      final server = await _LoopbackSupabaseServer.start((_) => '[]');
      addTearDown(server.close);

      final realClient = supabase.SupabaseClient(server.baseUrl, 'anon-key');
      addTearDown(realClient.dispose);

      final fakeAuth = _FakeGoTrueClient()..onGetSession = () async => null;
      final ds = SupabaseCardDataSource(
        client: _DelegatedSupabaseClient(realClient, fakeAuth),
      );

      await expectLater(
        ds.getCards(),
        throwsA(isA<supabase.AuthSessionMissingException>()),
      );

      fakeAuth.onGetSession = () async => _FakeSession(isExpired: true);
      await expectLater(
        ds.createCustomCard(
          accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
          cardholderName: 'Alice Nova',
          idempotencyKey: 'f1111111-1111-4111-8111-111111111101',
        ),
        throwsA(isA<supabase.AuthSessionMissingException>()),
      );
      await expectLater(
        ds.setCardStatus(
          cardId: '3c3864a9-4cf2-4042-81e0-082695c3a118',
          status: 'frozen',
          idempotencyKey: 'f1111111-1111-4111-8111-111111111102',
        ),
        throwsA(isA<supabase.AuthSessionMissingException>()),
      );
      expect(server.requests, isEmpty);
    });

    test(
      'getCards uses explicit non-CVV column projection and deterministic ordering',
      () async {
        final server = await _LoopbackSupabaseServer.start(
          (_) => jsonEncode(<Map<String, dynamic>>[_validCardRow()]),
        );
        addTearDown(server.close);

        final realClient = supabase.SupabaseClient(server.baseUrl, 'anon-key');
        addTearDown(realClient.dispose);

        final fakeAuth = _FakeGoTrueClient()
          ..onGetSession = () async => _FakeSession();
        final ds = SupabaseCardDataSource(
          client: _DelegatedSupabaseClient(realClient, fakeAuth),
        );

        final cards = await ds.getCards();
        expect(cards, hasLength(1));
        expect(server.requests, hasLength(1));

        final req = server.requests.single;
        expect(req.method, 'GET');
        expect(req.uri.path, '/rest/v1/virtual_cards');
        final selectParam = req.uri.queryParameters['select'] ?? '';
        expect(selectParam, isNot(contains('*')));
        expect(selectParam.toLowerCase(), isNot(contains('cvv')));
        expect(selectParam, contains('display_number'));
        expect(
          req.uri.queryParameters['order'],
          'created_at.asc.nullslast,id.asc.nullslast',
        );
      },
    );

    test(
      'createCustomCard and setCardStatus invoke exact RPCs, named params, and parse composite shapes',
      () async {
        final customRow = _validCardRow(
          id: '11111111-1111-4111-8111-111111111111',
          cardKind: 'custom',
          cardholderName: 'Alice Nova',
        );
        final frozenRow = _validCardRow(
          id: '11111111-1111-4111-8111-111111111111',
          cardKind: 'custom',
          cardholderName: 'Alice Nova',
          status: 'frozen',
        );

        final server = await _LoopbackSupabaseServer.start((req) {
          if (req.uri.path.endsWith('/rpc/create_virtual_card')) {
            return jsonEncode(customRow);
          }
          if (req.uri.path.endsWith('/rpc/set_virtual_card_status')) {
            // Also verify 1-element list composite shape handling.
            return jsonEncode(<Map<String, dynamic>>[frozenRow]);
          }
          return 'null';
        });
        addTearDown(server.close);

        final realClient = supabase.SupabaseClient(server.baseUrl, 'anon-key');
        addTearDown(realClient.dispose);

        final fakeAuth = _FakeGoTrueClient()
          ..onGetSession = () async => _FakeSession();
        final ds = SupabaseCardDataSource(
          client: _DelegatedSupabaseClient(realClient, fakeAuth),
        );

        final created = await ds.createCustomCard(
          accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
          cardholderName: 'Alice Nova',
          idempotencyKey: 'f1111111-1111-4111-8111-111111111101',
        );
        expect(created.cardholderName, 'Alice Nova');

        final updated = await ds.setCardStatus(
          cardId: '11111111-1111-4111-8111-111111111111',
          status: 'FROZEN',
          idempotencyKey: 'f1111111-1111-4111-8111-111111111102',
        );
        expect(updated.status, VirtualCardStatus.frozen);

        expect(server.requests, hasLength(2));
        expect(server.requests[0].uri.path, '/rest/v1/rpc/create_virtual_card');
        expect(jsonDecode(server.requests[0].body), <String, dynamic>{
          'p_account_id': '795cabaa-6e00-419e-a748-243cd5c37a8f',
          'p_cardholder_name': 'Alice Nova',
          'p_idempotency_key': 'f1111111-1111-4111-8111-111111111101',
        });
        expect(
          server.requests[1].uri.path,
          '/rest/v1/rpc/set_virtual_card_status',
        );
        expect(jsonDecode(server.requests[1].body), <String, dynamic>{
          'p_card_id': '11111111-1111-4111-8111-111111111111',
          'p_status': 'frozen',
          'p_idempotency_key': 'f1111111-1111-4111-8111-111111111102',
        });
      },
    );

    test(
      'throws FormatException when RPC returns non-object payload',
      () async {
        final server = await _LoopbackSupabaseServer.start((_) => '"bad"');
        addTearDown(server.close);

        final realClient = supabase.SupabaseClient(server.baseUrl, 'anon-key');
        addTearDown(realClient.dispose);

        final fakeAuth = _FakeGoTrueClient()
          ..onGetSession = () async => _FakeSession();
        final ds = SupabaseCardDataSource(
          client: _DelegatedSupabaseClient(realClient, fakeAuth),
        );

        await expectLater(
          ds.createCustomCard(
            accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
            cardholderName: 'Alice Nova',
            idempotencyKey: 'f1111111-1111-4111-8111-111111111101',
          ),
          throwsFormatException,
        );
      },
    );
  });
}
