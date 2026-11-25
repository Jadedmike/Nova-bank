import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_transaction_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeTransactionDataSource implements SupabaseTransactionDataSource {
  final List<String> calls = <String>[];
  String? lastAccountId;
  int? lastLimit;
  TransactionCursor? lastCursor;
  RemoteTransactionPageResult pageToReturn = const RemoteTransactionPageResult(
    records: <RemoteBankTransactionRecord>[],
    nextCursor: null,
    hasMore: false,
  );
  Object? nextError;

  @override
  Future<RemoteTransactionPageResult> getTransactionsPage({
    required String accountId,
    int limit = TransactionRepository.defaultPageLimit,
    TransactionCursor? cursor,
  }) async {
    calls.add('getTransactionsPage');
    lastAccountId = accountId;
    lastLimit = limit;
    lastCursor = cursor;
    if (nextError != null) {
      throw nextError!;
    }
    return pageToReturn;
  }
}

RemoteBankTransactionRecord _record({
  String id = '10000000-0000-4000-8000-000000000001',
  String accountId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  BankTransactionType type = BankTransactionType.deposit,
  int amountMinorUnits = 5000,
  DateTime? createdAt,
}) {
  return RemoteBankTransactionRecord(
    id: id,
    accountId: accountId,
    type: type,
    amountMinorUnits: amountMinorUnits,
    currencyCode: 'USD',
    fractionalDigits: 2,
    description: 'Deposit',
    status: 'completed',
    transferId: null,
    createdAt: createdAt ?? DateTime.utc(2026, 11, 25, 10, 0),
  );
}

void main() {
  late _FakeTransactionDataSource fakeDataSource;
  late SupabaseTransactionRepository repository;

  setUp(() {
    fakeDataSource = _FakeTransactionDataSource();
    repository = SupabaseTransactionRepository(dataSource: fakeDataSource);
  });

  group('SupabaseTransactionRepository', () {
    test(
      'returns mapped TransactionPage preserving nextCursor and empty page',
      () async {
        final emptyResult = await repository.getTransactionsPage(
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );
        expect(emptyResult, isA<Success<TransactionPage>>());
        expect(emptyResult.valueOrNull!.items, isEmpty);
        expect(emptyResult.valueOrNull!.hasMore, isFalse);
        expect(emptyResult.valueOrNull!.nextCursor, isNull);

        final t1 = DateTime.utc(2026, 11, 25, 10, 1);
        final cursor = TransactionCursor(
          createdAt: t1,
          id: '10000000-0000-4000-8000-000000000001',
        );
        fakeDataSource.pageToReturn = RemoteTransactionPageResult(
          records: <RemoteBankTransactionRecord>[_record(createdAt: t1)],
          nextCursor: cursor,
          hasMore: true,
        );

        final pageResult = await repository.getTransactionsPage(
          accountId: ' aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa ',
          limit: 10,
        );
        expect(pageResult.valueOrNull!.items, hasLength(1));
        expect(pageResult.valueOrNull!.items.first.amount.minorUnits, 5000);
        expect(pageResult.valueOrNull!.hasMore, isTrue);
        expect(pageResult.valueOrNull!.nextCursor, equals(cursor));
        expect(
          fakeDataSource.lastAccountId,
          'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );
        expect(fakeDataSource.lastLimit, 10);
      },
    );

    test(
      'getTransactions delegates through bounded getTransactionsPage',
      () async {
        fakeDataSource.pageToReturn = RemoteTransactionPageResult(
          records: <RemoteBankTransactionRecord>[_record()],
          nextCursor: null,
          hasMore: false,
        );

        final result = await repository.getTransactions(
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        );
        expect(result.valueOrNull, hasLength(1));
        expect(fakeDataSource.lastLimit, TransactionRepository.maxPageLimit);
      },
    );

    test(
      'validates accountId, limit bounds, and cursor UUID before calling datasource',
      () async {
        expect(
          (await repository.getTransactionsPage(
            accountId: '   ',
          )).failureOrNull,
          const ValidationFailure(field: 'accountId', code: 'empty'),
        );
        expect(
          (await repository.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            limit: 0,
          )).failureOrNull,
          const ValidationFailure(field: 'limit', code: 'out_of_range'),
        );
        expect(
          (await repository.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            limit: 101,
          )).failureOrNull,
          const ValidationFailure(field: 'limit', code: 'out_of_range'),
        );
        expect(
          (await repository.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
            cursor: TransactionCursor(
              createdAt: DateTime.utc(2026, 11, 25),
              id: 'not-a-uuid',
            ),
          )).failureOrNull,
          const ValidationFailure(field: 'cursor', code: 'invalid_cursor'),
        );
        expect(fakeDataSource.calls, isEmpty);
      },
    );

    test(
      'maps RLS, session, auth refresh, network, timeout, and malformed record errors accurately',
      () async {
        final cases = <({Object error, Matcher matcher})>[
          (
            error: const supabase.PostgrestException(
              message: 'permission denied',
              code: '42501',
            ),
            matcher: equals(
              const UnauthorizedFailure(
                resource: 'get_transactions_page',
                action: 'database',
              ),
            ),
          ),
          (
            error: const supabase.PostgrestException(
              message: 'Authentication required',
              code: '28000',
            ),
            matcher: equals(
              const UnauthenticatedFailure(code: 'session_expired'),
            ),
          ),
          (
            error: supabase.AuthSessionMissingException(),
            matcher: equals(
              const UnauthenticatedFailure(code: 'session_expired'),
            ),
          ),
          (
            error: supabase.AuthRetryableFetchException(message: 'Offline'),
            matcher: isA<NetworkFailure>(),
          ),
          (
            error: const SocketException('No route'),
            matcher: isA<NetworkFailure>(),
          ),
          (
            error: TimeoutException('Query timed out'),
            matcher: isA<TimeoutFailure>(),
          ),
          (
            error: const FormatException('Malformed row'),
            matcher: isA<UnexpectedFailure>(),
          ),
        ];

        for (final c in cases) {
          fakeDataSource.nextError = c.error;
          final result = await repository.getTransactionsPage(
            accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
          );
          expect(result.failureOrNull, c.matcher);
        }
      },
    );

    test('does not swallow Dart Error programming defects', () async {
      fakeDataSource.nextError = StateError('programming bug');
      await expectLater(
        repository.getTransactionsPage(
          accountId: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
        ),
        throwsStateError,
      );
    });
  });
}
