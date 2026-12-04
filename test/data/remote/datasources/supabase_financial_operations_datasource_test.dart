import 'dart:convert';
import 'dart:io';

import 'package:bank_systm/data/remote/datasources/supabase_account_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _RecordedRpcRequest {
  final String path;
  final Map<String, dynamic>? jsonBody;

  const _RecordedRpcRequest({required this.path, required this.jsonBody});
}

class _LoopbackRpcServer {
  final HttpServer _server;
  final List<_RecordedRpcRequest> requests = <_RecordedRpcRequest>[];
  String Function(_RecordedRpcRequest req) handler;

  _LoopbackRpcServer._(this._server, this.handler) {
    _server.listen((HttpRequest req) async {
      final rawBody = await utf8.decoder.bind(req).join();
      final decoded = rawBody.trim().isEmpty ? null : jsonDecode(rawBody);
      final recorded = _RecordedRpcRequest(
        path: req.uri.path,
        jsonBody: decoded is Map<String, dynamic> ? decoded : null,
      );
      requests.add(recorded);
      req.response.statusCode = HttpStatus.ok;
      req.response.headers.set('content-type', 'application/json');
      req.response.write(handler(recorded));
      await req.response.close();
    });
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}';

  static Future<_LoopbackRpcServer> start(
    String Function(_RecordedRpcRequest req) handler,
  ) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    return _LoopbackRpcServer._(server, handler);
  }

  Future<void> close() => _server.close(force: true);
}

String _validSessionJson() {
  final exp =
      DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch ~/
      1000;
  return jsonEncode(<String, dynamic>{
    'access_token': 'valid-access-token',
    'token_type': 'bearer',
    'expires_in': 3600,
    'expires_at': exp,
    'refresh_token': 'refresh-token-1',
    'user': <String, dynamic>{
      'id': '10000000-0000-4000-8000-000000000001',
      'aud': 'authenticated',
      'email': 'admin@novabank.test',
      'app_metadata': const <String, dynamic>{},
      'user_metadata': const <String, dynamic>{},
      'created_at': '2026-11-26T10:00:00.000Z',
    },
  });
}

void main() {
  group('SupabaseAccountDataSource financial RPCs', () {
    Future<supabase.SupabaseClient> buildClient(
      _LoopbackRpcServer server,
    ) async {
      final client = supabase.SupabaseClient(
        server.baseUrl,
        'sb_publishable_demo_key_123',
        authOptions: const supabase.AuthClientOptions(autoRefreshToken: false),
      );
      addTearDown(client.dispose);
      await client.auth.recoverSession(_validSessionJson());
      return client;
    }

    test(
      'invokes is_current_user_admin, admin_deposit, withdraw_funds, and transfer_funds with exact SQL parameter names and parses responses without fabricating recipient UUID',
      () async {
        final server = await _LoopbackRpcServer.start((req) {
          switch (req.path) {
            case '/rest/v1/rpc/is_current_user_admin':
              return 'true';
            case '/rest/v1/rpc/admin_deposit':
              return jsonEncode(<String, dynamic>{
                'transaction_id': 'tx-dep-1',
                'account_number': 'NB-900002',
                'amount_minor_units': 12500,
                'balance_minor_units': 62500,
                'currency_code': 'USD',
                'fractional_digits': 2,
                'performed_by_user_id': '10000000-0000-4000-8000-000000000001',
                'created_at': '2026-11-26T12:00:00.000Z',
              });
            case '/rest/v1/rpc/withdraw_funds':
              return jsonEncode(<String, dynamic>{
                'transaction_id': 'tx-wd-1',
                'account_id': 'a2000000-0000-4000-8000-000000000002',
                'account_number': 'NB-900002',
                'amount_minor_units': 5000,
                'balance_minor_units': 57500,
                'currency_code': 'USD',
                'fractional_digits': 2,
                'performed_by_user_id': '20000000-0000-4000-8000-000000000002',
                'created_at': '2026-11-26T12:01:00.000Z',
              });
            case '/rest/v1/rpc/transfer_funds':
              return jsonEncode(<String, dynamic>{
                'transfer_id': 'tr-1',
                'sender_account_id': 'a2000000-0000-4000-8000-000000000002',
                'sender_account_number': 'NB-900002',
                'recipient_account_number': 'NB-900003',
                'sender_transaction_id': 'tx-debit-1',
                'recipient_transaction_id': 'tx-credit-1',
                'amount_minor_units': 15000,
                'sender_balance_minor_units': 42500,
                'currency_code': 'USD',
                'fractional_digits': 2,
                'performed_by_user_id': '20000000-0000-4000-8000-000000000002',
                'created_at': '2026-11-26T12:02:00.000Z',
              });
            default:
              return '{}';
          }
        });
        addTearDown(server.close);

        final client = await buildClient(server);
        final dataSource = SupabaseAccountDataSource(client: client);
        const key = '33333333-3333-4333-8333-333333333301';

        expect(await dataSource.isCurrentUserAdmin(), isTrue);

        final depRecord = await dataSource.adminDeposit(
          targetAccountNumber: 'nb-900002',
          amountMinorUnits: 12500,
          currencyCode: 'usd',
          idempotencyKey: key,
          description: 'Funding',
        );
        expect(server.requests[1].path, '/rest/v1/rpc/admin_deposit');
        expect(server.requests[1].jsonBody, <String, dynamic>{
          'p_target_account_number': 'NB-900002',
          'p_amount_minor_units': 12500,
          'p_currency_code': 'USD',
          'p_idempotency_key': key,
          'p_description': 'Funding',
        });
        final depDomain = depRecord.toDomain();
        expect(depDomain.accountNumber, 'NB-900002');
        expect(depDomain.amount.minorUnits, 12500);
        expect(depDomain.balance.minorUnits, 62500);

        final wdRecord = await dataSource.withdrawFunds(
          amountMinorUnits: 5000,
          currencyCode: 'USD',
          idempotencyKey: key,
        );
        expect(server.requests[2].path, '/rest/v1/rpc/withdraw_funds');
        expect(server.requests[2].jsonBody, <String, dynamic>{
          'p_amount_minor_units': 5000,
          'p_currency_code': 'USD',
          'p_idempotency_key': key,
        });
        expect(wdRecord.toAccountDomain().balance.minorUnits, 57500);

        final trfRecord = await dataSource.transferFunds(
          recipientAccountNumber: 'nb-900003',
          amountMinorUnits: 15000,
          currencyCode: 'USD',
          idempotencyKey: key,
        );
        expect(server.requests[3].path, '/rest/v1/rpc/transfer_funds');
        expect(server.requests[3].jsonBody, <String, dynamic>{
          'p_recipient_account_number': 'NB-900003',
          'p_amount_minor_units': 15000,
          'p_currency_code': 'USD',
          'p_idempotency_key': key,
        });
        final trfDomain = trfRecord.toDomain();
        expect(trfDomain.recipientAccountId, isNull);
        expect(trfDomain.recipientAccountNumber, 'NB-900003');
        expect(trfDomain.transferId, 'tr-1');
      },
    );

    test('rejects malformed RPC responses with FormatException', () async {
      final server = await _LoopbackRpcServer.start((_) => '{"bad": true}');
      addTearDown(server.close);
      final client = await buildClient(server);
      final dataSource = SupabaseAccountDataSource(client: client);
      const key = '33333333-3333-4333-8333-333333333301';

      await expectLater(dataSource.isCurrentUserAdmin(), throwsFormatException);
      await expectLater(
        dataSource.adminDeposit(
          targetAccountNumber: 'NB-900002',
          amountMinorUnits: 1000,
          currencyCode: 'USD',
          idempotencyKey: key,
        ),
        throwsFormatException,
      );
      await expectLater(
        dataSource.withdrawFunds(
          amountMinorUnits: 1000,
          currencyCode: 'USD',
          idempotencyKey: key,
        ),
        throwsFormatException,
      );
      await expectLater(
        dataSource.transferFunds(
          recipientAccountNumber: 'NB-900003',
          amountMinorUnits: 1000,
          currencyCode: 'USD',
          idempotencyKey: key,
        ),
        throwsFormatException,
      );
    });
  });
}
