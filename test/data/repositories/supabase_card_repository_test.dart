import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_card_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_card_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _FakeCardDataSource implements SupabaseCardDataSource {
  List<RemoteVirtualCardRecord> cardsToReturn =
      const <RemoteVirtualCardRecord>[];
  RemoteVirtualCardRecord? cardToReturn;
  Object? nextError;
  String? lastAccountId;
  String? lastCardholderName;
  String? lastCardId;
  String? lastStatus;
  String? lastIdempotencyKey;
  int callCount = 0;

  @override
  Future<List<RemoteVirtualCardRecord>> getCards() async {
    callCount += 1;
    if (nextError != null) throw nextError!;
    return cardsToReturn;
  }

  @override
  Future<RemoteVirtualCardRecord> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    callCount += 1;
    lastAccountId = accountId;
    lastCardholderName = cardholderName;
    lastIdempotencyKey = idempotencyKey;
    if (nextError != null) throw nextError!;
    return cardToReturn!;
  }

  @override
  Future<RemoteVirtualCardRecord> setCardStatus({
    required String cardId,
    required String status,
    required String idempotencyKey,
  }) async {
    callCount += 1;
    lastCardId = cardId;
    lastStatus = status;
    lastIdempotencyKey = idempotencyKey;
    if (nextError != null) throw nextError!;
    return cardToReturn!;
  }
}

RemoteVirtualCardRecord _dto({
  String id = '11111111-1111-4111-8111-111111111111',
  VirtualCardKind kind = VirtualCardKind.custom,
  String? name = 'Alice Nova',
  VirtualCardStatus status = VirtualCardStatus.active,
}) {
  final now = DateTime.utc(2026, 12, 3, 1, 0);
  return RemoteVirtualCardRecord(
    id: id,
    ownerUserId: '82625459-dfe7-4667-8741-9191e129ff89',
    accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
    kind: kind,
    cardholderName: name,
    displayNumber: 'NV-DEMO-9238-8955',
    last4: '8955',
    expiryMonth: 12,
    expiryYear: 2030,
    status: status,
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  const validAccountId = '795cabaa-6e00-419e-a748-243cd5c37a8f';
  const validCardId = '11111111-1111-4111-8111-111111111111';
  const validIdemKey = 'f1111111-1111-4111-8111-111111111101';

  group('SupabaseCardRepository', () {
    test(
      'maps DTOs to VirtualCard and preserves caller idempotency key',
      () async {
        final ds = _FakeCardDataSource()
          ..cardsToReturn = <RemoteVirtualCardRecord>[
            _dto(kind: VirtualCardKind.defaultCard, name: null),
          ]
          ..cardToReturn = _dto();
        final repo = SupabaseCardRepository(dataSource: ds);

        final listRes = await repo.getCards();
        expect(listRes, isA<Success<List<VirtualCard>>>());
        expect((listRes as Success<List<VirtualCard>>).value, hasLength(1));

        final createRes = await repo.createCustomCard(
          accountId: validAccountId,
          cardholderName: '  Alice Nova  ',
          idempotencyKey: validIdemKey,
        );
        expect(createRes, isA<Success<VirtualCard>>());
        expect(ds.lastCardholderName, 'Alice Nova');
        expect(ds.lastIdempotencyKey, validIdemKey);

        ds.cardToReturn = _dto(status: VirtualCardStatus.frozen);
        final statusRes = await repo.setCardStatus(
          cardId: validCardId,
          status: VirtualCardStatus.frozen,
          idempotencyKey: validIdemKey,
        );
        expect(statusRes, isA<Success<VirtualCard>>());
        expect(
          (statusRes as Success<VirtualCard>).value.status,
          VirtualCardStatus.frozen,
        );
        expect(ds.lastStatus, 'frozen');
        expect(ds.lastIdempotencyKey, validIdemKey);
      },
    );

    test('validates inputs client-side without invoking datasource', () async {
      final ds = _FakeCardDataSource();
      final repo = SupabaseCardRepository(dataSource: ds);

      expect(
        await repo.createCustomCard(
          accountId: 'not-a-uuid',
          cardholderName: 'Alice Nova',
          idempotencyKey: validIdemKey,
        ),
        const Failure<VirtualCard>(
          ValidationFailure(field: 'accountId', code: 'invalid'),
        ),
      );
      expect(
        await repo.createCustomCard(
          accountId: validAccountId,
          cardholderName: 'A',
          idempotencyKey: validIdemKey,
        ),
        const Failure<VirtualCard>(
          ValidationFailure(field: 'cardholderName', code: 'invalid'),
        ),
      );
      expect(
        await repo.createCustomCard(
          accountId: validAccountId,
          cardholderName: 'Alice Nova',
          idempotencyKey: 'bad-key',
        ),
        const Failure<VirtualCard>(
          ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
        ),
      );
      expect(
        await repo.setCardStatus(
          cardId: validCardId,
          status: VirtualCardStatus.closed,
          idempotencyKey: validIdemKey,
        ),
        const Failure<VirtualCard>(
          ValidationFailure(field: 'cardStatus', code: 'invalid'),
        ),
      );
      expect(ds.callCount, 0);
    });

    test('maps PostgrestException and FormatException safely', () async {
      final ds = _FakeCardDataSource();
      final repo = SupabaseCardRepository(dataSource: ds);

      ds.nextError = const supabase.PostgrestException(
        message: 'Maximum custom virtual card limit reached',
        code: '22023',
        details: 'custom_card_limit_reached',
      );
      expect(
        await repo.createCustomCard(
          accountId: validAccountId,
          cardholderName: 'Alice Nova',
          idempotencyKey: validIdemKey,
        ),
        const Failure<VirtualCard>(
          ConflictFailure(
            resource: 'virtual_card',
            code: 'custom_card_limit_reached',
          ),
        ),
      );

      ds.nextError = const supabase.PostgrestException(
        message: 'Virtual card not found',
        code: 'P0002',
        details: 'virtual_card_not_found',
      );
      expect(
        await repo.setCardStatus(
          cardId: validCardId,
          status: VirtualCardStatus.frozen,
          idempotencyKey: validIdemKey,
        ),
        const Failure<VirtualCard>(NotFoundFailure(resource: 'virtual_card')),
      );

      ds.nextError = const FormatException('Malformed payload');
      final malformedRes = await repo.getCards();
      expect(malformedRes, isA<Failure<List<VirtualCard>>>());
      expect(
        (malformedRes as Failure<List<VirtualCard>>).failure,
        isA<UnexpectedFailure>(),
      );
    });
  });
}
