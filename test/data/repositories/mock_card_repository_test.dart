import 'dart:io';

import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_card_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late Box<Map> box;
  late MockBankStore store;
  late MockBankingApi api;
  late MockCardRepository repo;

  MockBankConfig buildConfig() => MockBankConfig(
    currencyCode: 'USD',
    initialUserBalance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
    demoRecipientAccountId: 'NB-100001',
    demoRecipientInitialBalance: Money.fromMinorUnits(
      100000,
      currencyCode: 'USD',
    ),
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('nova_mock_cards_test_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<Map>('mock_cards_state');
    store = MockBankStore(box: box, config: buildConfig());
    api = MockBankingApi(store: store);
    await api.initialize();
    repo = MockCardRepository(api: api);
  });

  tearDown(() async {
    await box.close();
    await Hive.deleteFromDisk();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('MockCardRepository & MockBankStore Virtual Cards parity', () {
    test(
      'backward compatibility: loads v1 snapshot lacking virtualCards and provisions default card once',
      () async {
        // Seed a legacy v1 snapshot with NO virtualCards key.
        await box.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': 1,
          'activeSessionUserId': 'usr-legacy',
          'users': <String, dynamic>{
            'usr-legacy': <String, dynamic>{
              'id': 'usr-legacy',
              'email': 'legacy@novabank.test',
              'normalizedEmail': 'legacy@novabank.test',
              'passwordHash': 'hash-1',
            },
          },
          'accounts': <String, dynamic>{
            'NB-100001': <String, dynamic>{
              'id': 'NB-100001',
              'accountNumber': 'NB-100001',
              'ownerUserId': MockBankConfig.demoRecipientOwnerId,
              'balanceMinorUnits': 100000,
              'currencyCode': 'USD',
              'fractionalDigits': 2,
              'status': 'active',
            },
            'NB-200001': <String, dynamic>{
              'id': 'NB-200001',
              'accountNumber': 'NB-200001',
              'ownerUserId': 'usr-legacy',
              'balanceMinorUnits': 500000,
              'currencyCode': 'USD',
              'fractionalDigits': 2,
              'status': 'active',
            },
          },
          'transactionsByAccount': <String, dynamic>{
            'NB-100001': <dynamic>[],
            'NB-200001': <dynamic>[],
          },
          'transferReceipts': <String, dynamic>{},
        });

        await store.initialize();
        final firstRead = await repo.getCards();
        expect(firstRead, isA<Success<List<VirtualCard>>>());
        final cards = (firstRead as Success<List<VirtualCard>>).value;
        expect(cards, hasLength(1));
        expect(cards.single.kind, VirtualCardKind.defaultCard);
        expect(cards.single.cardholderName, isNull);
        expect(cards.single.accountId, 'NB-200001');

        // Repeated getCards preserves exact same default card without duplicates.
        final secondRead = await repo.getCards();
        final cardsAgain = (secondRead as Success<List<VirtualCard>>).value;
        expect(cardsAgain, hasLength(1));
        expect(cardsAgain.single.id, cards.single.id);
      },
    );

    test(
      'supports custom card creation, 5-card cap including frozen cards, status transitions, idempotency, and never persists CVV',
      () async {
        final regRes = await api.register(
          email: 'alice@novabank.test',
          password: 'Password123!',
        );
        expect(regRes, isA<Success<Object?>>());

        final initialCards =
            (await repo.getCards() as Success<List<VirtualCard>>).value;
        expect(initialCards, hasLength(1));
        final defaultCard = initialCards.single;
        expect(defaultCard.kind, VirtualCardKind.defaultCard);
        expect(defaultCard.cardholderName, isNull);
        final accountId = defaultCard.accountId;

        // Custom card creation + idempotent replay + mismatch rejection.
        final createRes = await repo.createCustomCard(
          accountId: accountId,
          cardholderName: '  Alice Nova  ',
          idempotencyKey: 'idem-create-1',
        );
        expect(createRes, isA<Success<VirtualCard>>());
        final custom1 = (createRes as Success<VirtualCard>).value;
        expect(custom1.kind, VirtualCardKind.custom);
        expect(custom1.cardholderName, 'Alice Nova');

        final replayRes = await repo.createCustomCard(
          accountId: accountId,
          cardholderName: 'Alice Nova',
          idempotencyKey: 'idem-create-1',
        );
        expect((replayRes as Success<VirtualCard>).value.id, custom1.id);

        final mismatchRes = await repo.createCustomCard(
          accountId: accountId,
          cardholderName: 'Different Name',
          idempotencyKey: 'idem-create-1',
        );
        expect(
          mismatchRes,
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'create_virtual_card',
              code: 'idempotency_key_reused',
            ),
          ),
        );

        // Cross-user / non-owned account rejected without leaving partial state.
        expect(
          await repo.createCustomCard(
            accountId: 'NB-100001',
            cardholderName: 'Unauthorized Account',
            idempotencyKey: 'idem-fail-1',
          ),
          const Failure<VirtualCard>(NotFoundFailure(resource: 'account')),
        );

        // Create cards #2..#5 to hit the 5-card limit.
        for (var i = 2; i <= 5; i++) {
          final res = await repo.createCustomCard(
            accountId: accountId,
            cardholderName: 'Alice Card $i',
            idempotencyKey: 'idem-create-$i',
          );
          expect(res, isA<Success<VirtualCard>>());
        }

        // 6th custom card rejected.
        expect(
          await repo.createCustomCard(
            accountId: accountId,
            cardholderName: 'Alice Sixth',
            idempotencyKey: 'idem-create-6',
          ),
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'virtual_card',
              code: 'custom_card_limit_reached',
            ),
          ),
        );

        // Freeze custom1 via setCardStatus, verify replay, mismatch, and cap still blocks 6th card.
        final freezeRes = await repo.setCardStatus(
          cardId: custom1.id,
          status: VirtualCardStatus.frozen,
          idempotencyKey: 'idem-status-1',
        );
        expect(
          (freezeRes as Success<VirtualCard>).value.status,
          VirtualCardStatus.frozen,
        );

        // Frozen card still counts toward the 5-card cap.
        expect(
          await repo.createCustomCard(
            accountId: accountId,
            cardholderName: 'Alice Frozen Cap',
            idempotencyKey: 'idem-create-7',
          ),
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'virtual_card',
              code: 'custom_card_limit_reached',
            ),
          ),
        );

        // Already-matching status is safe and idempotent.
        final sameStatusRes = await repo.setCardStatus(
          cardId: custom1.id,
          status: VirtualCardStatus.frozen,
          idempotencyKey: 'idem-status-2',
        );
        expect(
          (sameStatusRes as Success<VirtualCard>).value.status,
          VirtualCardStatus.frozen,
        );

        // Unfreeze back to active.
        final unfreezeRes = await repo.setCardStatus(
          cardId: custom1.id,
          status: VirtualCardStatus.active,
          idempotencyKey: 'idem-status-3',
        );
        expect(
          (unfreezeRes as Success<VirtualCard>).value.status,
          VirtualCardStatus.active,
        );

        // Closed target rejected.
        expect(
          await repo.setCardStatus(
            cardId: custom1.id,
            status: VirtualCardStatus.closed,
            idempotencyKey: 'idem-status-4',
          ),
          const Failure<VirtualCard>(
            ValidationFailure(field: 'cardStatus', code: 'invalid'),
          ),
        );

        // Verify zero CVV keys are persisted in Hive.
        final rawSnapshot = box.get(MockBankStore.stateKey)!;
        final rawCards = rawSnapshot['virtualCards'] as Map<dynamic, dynamic>;
        for (final entry in rawCards.values) {
          final cardMap = entry as Map<dynamic, dynamic>;
          expect(cardMap.containsKey('cvv'), isFalse);
          expect(cardMap.containsKey('cvc'), isFalse);
          expect(cardMap.containsKey('securityCode'), isFalse);
        }
      },
    );
  });
}
