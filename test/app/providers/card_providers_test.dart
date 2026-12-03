import 'dart:async';
import 'dart:ui' show Locale;

import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/app/providers/card_providers.dart';
import 'package:bank_systm/app/providers/dashboard_providers.dart';
import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/card_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAccountRepository implements AccountRepository {
  FutureOr<Result<BankAccount?>> Function()? onGetCurrentAccount;
  FutureOr<Result<List<BankAccount>>> Function()? onGetAccounts;
  FutureOr<Result<BankAccount>> Function(String currencyCode)? onProvision;

  @override
  Future<Result<bool>> isCurrentUserAdmin() async => const Success<bool>(false);

  @override
  Future<Result<BankAccount?>> getCurrentAccount() async {
    return onGetCurrentAccount != null
        ? await onGetCurrentAccount!()
        : const Success<BankAccount?>(null);
  }

  @override
  Future<Result<List<BankAccount>>> getAccounts() async {
    return onGetAccounts != null
        ? await onGetAccounts!()
        : const Success<List<BankAccount>>(<BankAccount>[]);
  }

  @override
  Future<Result<BankAccount>> provisionPrimaryAccount({
    String currencyCode = 'USD',
  }) async {
    return onProvision != null
        ? await onProvision!(currencyCode)
        : const Failure<BankAccount>(UnexpectedFailure());
  }

  @override
  Future<Result<BankAccount>> getAccountById({
    required String accountId,
  }) async => const Failure<BankAccount>(NotFoundFailure(resource: 'account'));

  @override
  Future<Result<AdminDepositReceipt>> adminDeposit({
    required String targetAccountNumber,
    required Money amount,
    required String idempotencyKey,
    String? description,
  }) async => const Failure<AdminDepositReceipt>(UnexpectedFailure());

  @override
  Future<Result<BankAccount>> deposit({
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<BankAccount>(UnexpectedFailure());

  @override
  Future<Result<BankAccount>> withdraw({
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<BankAccount>(UnexpectedFailure());

  @override
  Future<Result<TransferReceipt>> transfer({
    required String recipientAccountId,
    required Money amount,
    required String idempotencyKey,
  }) async => const Failure<TransferReceipt>(UnexpectedFailure());
}

class _FakeCardRepository implements CardRepository {
  int getCardsCalls = 0;
  int createCalls = 0;
  int statusCalls = 0;
  FutureOr<Result<List<VirtualCard>>> Function()? onGetCards;
  FutureOr<Result<VirtualCard>> Function(
    String accountId,
    String cardholderName,
    String idempotencyKey,
  )?
  onCreateCustomCard;
  FutureOr<Result<VirtualCard>> Function(
    String cardId,
    VirtualCardStatus status,
    String idempotencyKey,
  )?
  onSetCardStatus;

  @override
  Future<Result<List<VirtualCard>>> getCards() async {
    getCardsCalls += 1;
    return onGetCards != null
        ? await onGetCards!()
        : const Success<List<VirtualCard>>(<VirtualCard>[]);
  }

  @override
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    createCalls += 1;
    return onCreateCustomCard != null
        ? await onCreateCustomCard!(accountId, cardholderName, idempotencyKey)
        : const Failure<VirtualCard>(UnexpectedFailure());
  }

  @override
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) async {
    statusCalls += 1;
    return onSetCardStatus != null
        ? await onSetCardStatus!(cardId, status, idempotencyKey)
        : const Failure<VirtualCard>(UnexpectedFailure());
  }
}

BankAccount _account({
  String id = 'acc-1',
  String ownerUserId = 'usr-1',
  String accountNumber = 'NB-10000001',
  BankAccountStatus status = BankAccountStatus.active,
}) {
  return BankAccount(
    id: id,
    ownerUserId: ownerUserId,
    accountNumber: accountNumber,
    balance: Money.fromMinorUnits(10000, currencyCode: 'USD'),
    status: status,
  );
}

VirtualCard _card({
  String id = 'card-default',
  String ownerUserId = 'usr-1',
  String accountId = 'acc-1',
  VirtualCardKind kind = VirtualCardKind.defaultCard,
  String? cardholderName,
  String displayNumber = 'NV-DEMO-1234-5678',
  String last4 = '5678',
  VirtualCardStatus status = VirtualCardStatus.active,
  int minuteOffset = 0,
}) {
  return VirtualCard(
    id: id,
    ownerUserId: ownerUserId,
    accountId: accountId,
    kind: kind,
    cardholderName: cardholderName,
    displayNumber: displayNumber,
    last4: last4,
    expiryMonth: 12,
    expiryYear: 2030,
    status: status,
    createdAt: DateTime.utc(2026, 12, 3, 1, minuteOffset),
  );
}

Future<void> _flushMicrotasks() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('cardsProvider', () {
    test(
      'loads default card automatically when primary account is provisioned and supports refresh & failure',
      () async {
        final primary = _account();
        final defaultCard = _card();
        var hasProvisioned = false;

        final accountRepo = _FakeAccountRepository();
        accountRepo.onGetCurrentAccount = () =>
            Success<BankAccount?>(hasProvisioned ? primary : null);
        accountRepo.onProvision = (_) {
          hasProvisioned = true;
          return Success<BankAccount>(primary);
        };
        final cardRepo = _FakeCardRepository()
          ..onGetCards = () =>
              Success<List<VirtualCard>>(<VirtualCard>[defaultCard]);

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final accountSub = container.listen(
          accountDashboardProvider,
          (_, _) {},
        );
        final cardsSub = container.listen(cardsProvider, (_, _) {});
        addTearDown(accountSub.close);
        addTearDown(cardsSub.close);

        await _flushMicrotasks();
        expect(container.read(accountDashboardProvider).hasNoAccount, isTrue);
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(cardRepo.getCardsCalls, 0);

        // Provisioning primary account triggers automatic default card load.
        await container
            .read(accountDashboardProvider.notifier)
            .provisionPrimaryAccount();
        await _flushMicrotasks();

        final loaded = container.read(cardsProvider);
        expect(loaded.isLoading, isFalse);
        expect(loaded.defaultCard, equals(defaultCard));
        expect(loaded.customCards, isEmpty);
        expect(loaded.canCreateCustomCard, isTrue);

        // Refresh error updates failure state cleanly.
        cardRepo.onGetCards = () => const Failure<List<VirtualCard>>(
          NetworkFailure(code: 'network_unavailable'),
        );
        await container.read(cardsProvider.notifier).refresh();
        expect(container.read(cardsProvider).failure, isA<NetworkFailure>());
      },
    );

    test(
      'supports custom card creation, 5-card derived limit (including frozen), freeze/unfreeze, and concurrent submission guards',
      () async {
        final primary = _account();
        final defaultCard = _card();
        final createCompleter = Completer<Result<VirtualCard>>();
        final statusCompleter = Completer<Result<VirtualCard>>();

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(primary);
        final cardRepo = _FakeCardRepository()
          ..onGetCards = () => Success<List<VirtualCard>>(<VirtualCard>[
            defaultCard,
            _card(
              id: 'c1',
              kind: VirtualCardKind.custom,
              cardholderName: 'Card 1',
              displayNumber: 'NV-DEMO-0001-0001',
              last4: '0001',
              minuteOffset: 1,
            ),
            _card(
              id: 'c2',
              kind: VirtualCardKind.custom,
              cardholderName: 'Card 2',
              displayNumber: 'NV-DEMO-0001-0002',
              last4: '0002',
              status: VirtualCardStatus.frozen,
              minuteOffset: 2,
            ),
            _card(
              id: 'c3',
              kind: VirtualCardKind.custom,
              cardholderName: 'Card 3',
              displayNumber: 'NV-DEMO-0001-0003',
              last4: '0003',
              minuteOffset: 3,
            ),
            _card(
              id: 'c4',
              kind: VirtualCardKind.custom,
              cardholderName: 'Card 4',
              displayNumber: 'NV-DEMO-0001-0004',
              last4: '0004',
              minuteOffset: 4,
            ),
            _card(
              id: 'c-closed',
              kind: VirtualCardKind.custom,
              cardholderName: 'Closed Card',
              displayNumber: 'NV-DEMO-0001-0099',
              last4: '0099',
              status: VirtualCardStatus.closed,
              minuteOffset: 5,
            ),
          ]);
        cardRepo.onCreateCustomCard = (_, _, _) => createCompleter.future;
        cardRepo.onSetCardStatus = (_, _, _) => statusCompleter.future;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        // 4 non-closed custom cards (3 active + 1 frozen; closed excluded) => can create #5.
        final beforeCreate = container.read(cardsProvider);
        expect(beforeCreate.nonClosedCustomCardCount, 4);
        expect(beforeCreate.canCreateCustomCard, isTrue);
        expect(
          beforeCreate.canToggleStatus(
            beforeCreate.cards.firstWhere((c) => c.id == 'c-closed'),
          ),
          isFalse,
        );

        // Concurrent createCustomCard guard rejects overlapping submission.
        final firstCreate = container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: primary.id,
              cardholderName: 'Card 5',
              idempotencyKey: 'k5',
            );
        expect(container.read(cardsProvider).isCreating, isTrue);
        final duplicateCreate = await container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: primary.id,
              cardholderName: 'Card 5',
              idempotencyKey: 'k5',
            );
        expect(
          duplicateCreate,
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'create_virtual_card',
              code: 'submission_in_progress',
            ),
          ),
        );

        final card5 = _card(
          id: 'c5',
          kind: VirtualCardKind.custom,
          cardholderName: 'Card 5',
          displayNumber: 'NV-DEMO-0001-0005',
          last4: '0005',
          minuteOffset: 6,
        );
        createCompleter.complete(Success<VirtualCard>(card5));
        await firstCreate;

        final afterCreate = container.read(cardsProvider);
        expect(afterCreate.isCreating, isFalse);
        expect(afterCreate.nonClosedCustomCardCount, 5);
        expect(afterCreate.canCreateCustomCard, isFalse);

        // Freeze c1 + concurrent status toggle guard.
        final firstFreeze = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 's1',
            );
        expect(container.read(cardsProvider).isUpdatingCard('c1'), isTrue);
        final duplicateFreeze = await container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 's1',
            );
        expect(
          duplicateFreeze,
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'set_virtual_card_status',
              code: 'submission_in_progress',
            ),
          ),
        );

        statusCompleter.complete(
          Success<VirtualCard>(
            afterCreate.cards
                .firstWhere((c) => c.id == 'c1')
                .copyWith(status: VirtualCardStatus.frozen),
          ),
        );
        await firstFreeze;
        expect(
          container
              .read(cardsProvider)
              .cards
              .firstWhere((c) => c.id == 'c1')
              .status,
          VirtualCardStatus.frozen,
        );
      },
    );

    test(
      'clears state on logout/session bump and ignores stale async responses',
      () async {
        final user1Account = _account(id: 'acc-u1', ownerUserId: 'usr-1');
        final user2Account = _account(id: 'acc-u2', ownerUserId: 'usr-2');
        final user1Load = Completer<Result<List<VirtualCard>>>();
        final user2Card = _card(
          id: 'card-u2',
          ownerUserId: 'usr-2',
          accountId: 'acc-u2',
        );

        var currentAccount = user1Account;
        var isFirstLoad = true;

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(currentAccount);
        final cardRepo = _FakeCardRepository()
          ..onGetCards = () {
            if (isFirstLoad) {
              isFirstLoad = false;
              return user1Load.future;
            }
            return Success<List<VirtualCard>>(<VirtualCard>[user2Card]);
          };

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();
        expect(container.read(cardsProvider).isLoading, isTrue);

        // Switch authenticated session before User 1's request finishes.
        currentAccount = user2Account;
        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();

        // Complete User 1's stale request — must be ignored!
        user1Load.complete(
          Success<List<VirtualCard>>(<VirtualCard>[
            _card(id: 'card-u1', ownerUserId: 'usr-1', accountId: 'acc-u1'),
          ]),
        );
        await _flushMicrotasks();

        expect(
          container.read(cardsProvider).cards,
          equals(<VirtualCard>[user2Card]),
        );

        // Explicit clear() resets to idle.
        container.read(cardsProvider.notifier).clear();
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(container.read(cardsProvider).isLoading, isFalse);
      },
    );

    test(
      'refresh overlapping with createCustomCard preserves isCreating and never overwrites newly created card',
      () async {
        final primary = _account();
        final defaultCard = _card();
        final refreshedExtraCard = _card(
          id: 'c-refreshed',
          kind: VirtualCardKind.custom,
          cardholderName: 'Refreshed Card',
          displayNumber: 'NV-DEMO-0002-0001',
          last4: '0001',
          minuteOffset: 1,
        );
        final createdCard = _card(
          id: 'c-created',
          kind: VirtualCardKind.custom,
          cardholderName: 'Created Card',
          displayNumber: 'NV-DEMO-0002-0002',
          last4: '0002',
          minuteOffset: 2,
        );

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(primary);
        final cardRepo = _FakeCardRepository()
          ..onGetCards = () =>
              Success<List<VirtualCard>>(<VirtualCard>[defaultCard]);

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        // Case 1: Refresh finishes BEFORE createCustomCard commits.
        final refresh1 = Completer<Result<List<VirtualCard>>>();
        final create1 = Completer<Result<VirtualCard>>();
        cardRepo.onGetCards = () => refresh1.future;
        cardRepo.onCreateCustomCard = (_, _, _) => create1.future;

        final createFuture1 = container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: primary.id,
              cardholderName: 'Created Card',
              idempotencyKey: 'k-create-1',
            );
        expect(container.read(cardsProvider).isCreating, isTrue);

        final refreshFuture1 = container
            .read(cardsProvider.notifier)
            .refresh(showLoadingSpinner: true);
        expect(container.read(cardsProvider).isCreating, isTrue);
        expect(container.read(cardsProvider).isLoading, isTrue);

        refresh1.complete(
          Success<List<VirtualCard>>(<VirtualCard>[
            defaultCard,
            refreshedExtraCard,
          ]),
        );
        await refreshFuture1;
        // isCreating must stay true until createCustomCard itself finishes.
        expect(container.read(cardsProvider).isCreating, isTrue);
        expect(container.read(cardsProvider).isLoading, isFalse);

        create1.complete(Success<VirtualCard>(createdCard));
        await createFuture1;
        expect(container.read(cardsProvider).isCreating, isFalse);
        expect(
          container.read(cardsProvider).cards.map((c) => c.id),
          equals(<String>[defaultCard.id, 'c-refreshed', 'c-created']),
        );

        // Case 2: Refresh starts BEFORE createCustomCard commits and resolves AFTER.
        final staleRefresh = Completer<Result<List<VirtualCard>>>();
        final create2 = Completer<Result<VirtualCard>>();
        final laterCreatedCard = _card(
          id: 'c-created-2',
          kind: VirtualCardKind.custom,
          cardholderName: 'Second Created',
          displayNumber: 'NV-DEMO-0002-0003',
          last4: '0003',
          minuteOffset: 3,
        );
        cardRepo.onGetCards = () => staleRefresh.future;
        cardRepo.onCreateCustomCard = (_, _, _) => create2.future;

        final refreshFuture2 = container
            .read(cardsProvider.notifier)
            .refresh(showLoadingSpinner: true);
        final createFuture2 = container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: primary.id,
              cardholderName: 'Second Created',
              idempotencyKey: 'k-create-2',
            );

        create2.complete(Success<VirtualCard>(laterCreatedCard));
        await createFuture2;
        expect(
          container.read(cardsProvider).cards.any((c) => c.id == 'c-created-2'),
          isTrue,
        );

        // Stale refresh resolves with older list lacking c-created-2 -> must not overwrite!
        staleRefresh.complete(
          Success<List<VirtualCard>>(<VirtualCard>[defaultCard]),
        );
        await refreshFuture2;
        expect(container.read(cardsProvider).isLoading, isFalse);
        expect(
          container.read(cardsProvider).cards.any((c) => c.id == 'c-created-2'),
          isTrue,
        );
      },
    );

    test(
      'refresh overlapping with freeze/unfreeze preserves updatingCardIds and never reverts committed status',
      () async {
        final primary = _account();
        final defaultCard = _card();
        final customCard = _card(
          id: 'c1',
          kind: VirtualCardKind.custom,
          cardholderName: 'Alice',
          displayNumber: 'NV-DEMO-0003-0001',
          last4: '0001',
          minuteOffset: 1,
        );

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(primary);
        final cardRepo = _FakeCardRepository()
          ..onGetCards = () => Success<List<VirtualCard>>(<VirtualCard>[
            defaultCard,
            customCard,
          ]);

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        // Case 1: Refresh completes BEFORE freeze settles -> updatingCardIds preserved.
        final refresh1 = Completer<Result<List<VirtualCard>>>();
        final freeze1 = Completer<Result<VirtualCard>>();
        cardRepo.onGetCards = () => refresh1.future;
        cardRepo.onSetCardStatus = (_, _, _) => freeze1.future;

        final freezeFuture1 = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 's-freeze-1',
            );
        final refreshFuture1 = container.read(cardsProvider.notifier).refresh();

        refresh1.complete(
          Success<List<VirtualCard>>(<VirtualCard>[defaultCard, customCard]),
        );
        await refreshFuture1;
        expect(container.read(cardsProvider).isUpdatingCard('c1'), isTrue);

        freeze1.complete(
          Success<VirtualCard>(
            customCard.copyWith(status: VirtualCardStatus.frozen),
          ),
        );
        await freezeFuture1;
        expect(container.read(cardsProvider).isUpdatingCard('c1'), isFalse);
        expect(
          container
              .read(cardsProvider)
              .cards
              .firstWhere((c) => c.id == 'c1')
              .status,
          VirtualCardStatus.frozen,
        );

        // Case 2: Refresh starts BEFORE unfreeze commits and resolves AFTER.
        final staleRefresh = Completer<Result<List<VirtualCard>>>();
        final unfreezeCompleter = Completer<Result<VirtualCard>>();
        cardRepo.onGetCards = () => staleRefresh.future;
        cardRepo.onSetCardStatus = (_, _, _) => unfreezeCompleter.future;

        final refreshFuture2 = container
            .read(cardsProvider.notifier)
            .refresh(showLoadingSpinner: true);
        final unfreezeFuture = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.active,
              idempotencyKey: 's-unfreeze-1',
            );

        unfreezeCompleter.complete(
          Success<VirtualCard>(
            customCard.copyWith(status: VirtualCardStatus.active),
          ),
        );
        await unfreezeFuture;

        // Stale refresh returns older frozen snapshot -> must NOT revert active status!
        staleRefresh.complete(
          Success<List<VirtualCard>>(<VirtualCard>[
            defaultCard,
            customCard.copyWith(status: VirtualCardStatus.frozen),
          ]),
        );
        await refreshFuture2;
        expect(container.read(cardsProvider).isLoading, isFalse);
        expect(
          container
              .read(cardsProvider)
              .cards
              .firstWhere((c) => c.id == 'c1')
              .status,
          VirtualCardStatus.active,
        );
      },
    );

    test(
      'supports concurrent mutations on different cards, blocks duplicate same-card toggles, and clears loading flags on failure',
      () async {
        final primary = _account();
        final c1 = _card(
          id: 'c1',
          kind: VirtualCardKind.custom,
          cardholderName: 'Card One',
          displayNumber: 'NV-DEMO-0004-0001',
          last4: '0001',
          minuteOffset: 1,
        );
        final c2 = _card(
          id: 'c2',
          kind: VirtualCardKind.custom,
          cardholderName: 'Card Two',
          displayNumber: 'NV-DEMO-0004-0002',
          last4: '0002',
          minuteOffset: 2,
        );

        final c1Completer = Completer<Result<VirtualCard>>();
        final c2Completer = Completer<Result<VirtualCard>>();
        final createCompleter = Completer<Result<VirtualCard>>();

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(primary);
        final cardRepo = _FakeCardRepository();
        cardRepo.onGetCards = () =>
            Success<List<VirtualCard>>(<VirtualCard>[_card(), c1, c2]);
        cardRepo.onSetCardStatus = (cardId, _, _) =>
            cardId == 'c1' ? c1Completer.future : c2Completer.future;
        cardRepo.onCreateCustomCard = (_, _, _) => createCompleter.future;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        final c1Future = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 'k-c1',
            );
        final c2Future = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c2',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 'k-c2',
            );
        final createFuture = container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: primary.id,
              cardholderName: 'Card Three',
              idempotencyKey: 'k-c3',
            );

        final inFlightState = container.read(cardsProvider);
        expect(inFlightState.isUpdatingCard('c1'), isTrue);
        expect(inFlightState.isUpdatingCard('c2'), isTrue);
        expect(inFlightState.updatingCardIds, equals(<String>{'c1', 'c2'}));
        expect(inFlightState.isCreating, isTrue);

        // Duplicate toggle for c1 is blocked while c1 is still updating.
        final duplicateC1 = await container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: 'c1',
              status: VirtualCardStatus.frozen,
              idempotencyKey: 'k-c1-dup',
            );
        expect(
          duplicateC1,
          const Failure<VirtualCard>(
            ConflictFailure(
              resource: 'set_virtual_card_status',
              code: 'submission_in_progress',
            ),
          ),
        );

        // Failing c1 clears only c1's updating flag and preserves c2 + isCreating.
        c1Completer.complete(
          const Failure<VirtualCard>(NetworkFailure(code: 'network_down')),
        );
        await c1Future;
        final afterC1Failure = container.read(cardsProvider);
        expect(afterC1Failure.isUpdatingCard('c1'), isFalse);
        expect(afterC1Failure.isUpdatingCard('c2'), isTrue);
        expect(afterC1Failure.isCreating, isTrue);
        expect(afterC1Failure.failure, isA<NetworkFailure>());

        // Failing createCustomCard clears isCreating without disturbing c2.
        createCompleter.complete(
          const Failure<VirtualCard>(TimeoutFailure(operation: 'create_card')),
        );
        await createFuture;
        final afterCreateFailure = container.read(cardsProvider);
        expect(afterCreateFailure.isCreating, isFalse);
        expect(afterCreateFailure.isUpdatingCard('c2'), isTrue);
        expect(afterCreateFailure.failure, isA<TimeoutFailure>());

        // Succeeding c2 commits frozen status, clears updatingCardIds and failure.
        c2Completer.complete(
          Success<VirtualCard>(c2.copyWith(status: VirtualCardStatus.frozen)),
        );
        await c2Future;
        final settled = container.read(cardsProvider);
        expect(settled.updatingCardIds, isEmpty);
        expect(settled.isUpdatingCard('c2'), isFalse);
        expect(settled.failure, isNull);
        expect(
          settled.cards.firstWhere((c) => c.id == 'c2').status,
          VirtualCardStatus.frozen,
        );
      },
    );

    test(
      'ignores stale in-flight mutations and reads after clear() and authSessionEpoch bump',
      () async {
        final user1Account = _account(id: 'acc-u1', ownerUserId: 'usr-1');
        final user2Account = _account(id: 'acc-u2', ownerUserId: 'usr-2');
        final u1Default = _card(
          id: 'u1-default',
          ownerUserId: 'usr-1',
          accountId: 'acc-u1',
        );
        final u2Default = _card(
          id: 'u2-default',
          ownerUserId: 'usr-2',
          accountId: 'acc-u2',
          displayNumber: 'NV-DEMO-9999-0002',
          last4: '0002',
        );

        var currentAccount = user1Account;
        var currentCards = <VirtualCard>[u1Default];

        final staleCreate = Completer<Result<VirtualCard>>();
        final staleStatus = Completer<Result<VirtualCard>>();
        final staleRefresh = Completer<Result<List<VirtualCard>>>();
        var useStaleRefresh = false;

        final accountRepo = _FakeAccountRepository()
          ..onGetCurrentAccount = () => Success<BankAccount?>(currentAccount);
        final cardRepo = _FakeCardRepository();
        cardRepo.onGetCards = () => useStaleRefresh
            ? staleRefresh.future
            : Success<List<VirtualCard>>(currentCards);
        cardRepo.onCreateCustomCard = (_, _, _) => staleCreate.future;
        cardRepo.onSetCardStatus = (_, _, _) => staleStatus.future;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
            cardRepositoryProvider.overrideWithValue(cardRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(cardsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        // Start in-flight mutations + refresh for User 1, then call clear().
        useStaleRefresh = true;
        final refreshBeforeClear = container
            .read(cardsProvider.notifier)
            .refresh();
        final createBeforeClear = container
            .read(cardsProvider.notifier)
            .createCustomCard(
              accountId: user1Account.id,
              cardholderName: 'U1 Card',
              idempotencyKey: 'k-u1-create',
            );
        final statusBeforeClear = container
            .read(cardsProvider.notifier)
            .setCardStatus(
              cardId: u1Default.id,
              status: VirtualCardStatus.frozen,
              idempotencyKey: 'k-u1-status',
            );

        container.read(cardsProvider.notifier).clear();
        expect(container.read(cardsProvider).cards, isEmpty);
        expect(container.read(cardsProvider).isCreating, isFalse);
        expect(container.read(cardsProvider).updatingCardIds, isEmpty);

        // Switch session to User 2 and complete all User 1 in-flight operations.
        useStaleRefresh = false;
        currentAccount = user2Account;
        currentCards = <VirtualCard>[u2Default];
        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();

        staleRefresh.complete(
          Success<List<VirtualCard>>(<VirtualCard>[u1Default]),
        );
        staleCreate.complete(
          Success<VirtualCard>(
            _card(
              id: 'u1-custom',
              ownerUserId: 'usr-1',
              accountId: 'acc-u1',
              kind: VirtualCardKind.custom,
              cardholderName: 'U1 Card',
              displayNumber: 'NV-DEMO-8888-0001',
              last4: '0001',
            ),
          ),
        );
        staleStatus.complete(
          Success<VirtualCard>(
            u1Default.copyWith(status: VirtualCardStatus.frozen),
          ),
        );
        await Future.wait<void>(<Future<void>>[
          refreshBeforeClear,
          createBeforeClear,
          statusBeforeClear,
        ]);
        await _flushMicrotasks();

        // Only User 2's card may exist in cardsProvider.
        expect(
          container.read(cardsProvider).cards,
          equals(<VirtualCard>[u2Default]),
        );
        expect(container.read(cardsProvider).isCreating, isFalse);
        expect(container.read(cardsProvider).updatingCardIds, isEmpty);
        expect(container.read(cardsProvider).failure, isNull);
      },
    );
  });

  group('activeAccountsProvider', () {
    test(
      'exposes only active owned accounts, preselects primary, and handles empty/error/session changes',
      () async {
        final primary = _account(
          id: 'acc-primary',
          accountNumber: 'NB-10000001',
        );
        final secondaryActive = _account(
          id: 'acc-active-2',
          accountNumber: 'NB-10000002',
        );
        final frozen = _account(
          id: 'acc-frozen',
          accountNumber: 'NB-10000003',
          status: BankAccountStatus.frozen,
        );
        final closed = _account(
          id: 'acc-closed',
          accountNumber: 'NB-10000004',
          status: BankAccountStatus.closed,
        );

        var accountsResult = Success<List<BankAccount>>(<BankAccount>[
          secondaryActive,
          frozen,
          primary,
          closed,
        ]);

        final accountRepo = _FakeAccountRepository();
        accountRepo.onGetCurrentAccount = () => Success<BankAccount?>(primary);
        accountRepo.onGetAccounts = () => accountsResult;

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            accountRepositoryProvider.overrideWithValue(accountRepo),
          ],
        );
        addTearDown(container.dispose);

        final sub = container.listen(activeAccountsProvider, (_, _) {});
        addTearDown(sub.close);
        await _flushMicrotasks();

        final state = container.read(activeAccountsProvider);
        expect(state.isLoading, isFalse);
        expect(state.hasActiveAccounts, isTrue);
        expect(
          state.accounts.map((a) => a.id).toList(),
          equals(<String>['acc-active-2', 'acc-primary']),
        );
        expect(state.defaultSelectedAccountId, 'acc-primary');

        // No active accounts case.
        accountsResult = Success<List<BankAccount>>(<BankAccount>[
          frozen,
          closed,
        ]);
        await container.read(activeAccountsProvider.notifier).refresh();
        final emptyState = container.read(activeAccountsProvider);
        expect(emptyState.hasActiveAccounts, isFalse);
        expect(emptyState.defaultSelectedAccountId, isNull);

        // Error state + session change reload.
        accountRepo.onGetAccounts = () =>
            const Failure<List<BankAccount>>(NetworkFailure());
        await container.read(activeAccountsProvider.notifier).refresh();
        expect(
          container.read(activeAccountsProvider).failure,
          isA<NetworkFailure>(),
        );

        accountRepo.onGetAccounts = () =>
            Success<List<BankAccount>>(<BankAccount>[primary]);
        container.read(authSessionEpochProvider.notifier).bump();
        await _flushMicrotasks();
        expect(
          container.read(activeAccountsProvider).defaultSelectedAccountId,
          'acc-primary',
        );
      },
    );
  });

  group('Virtual Cards localization (EN & AR)', () {
    test(
      'generated AppLocalizations exposes all required Cards keys in English and Arabic',
      () {
        final en = lookupAppLocalizations(const Locale('en'));
        final ar = lookupAppLocalizations(const Locale('ar'));

        final pairs = <(String, String)>[
          (en.navCards, ar.navCards),
          (en.cardsTitle, ar.cardsTitle),
          (en.cardsSubtitle, ar.cardsSubtitle),
          (en.defaultVirtualCardLabel, ar.defaultVirtualCardLabel),
          (en.customVirtualCardLabel, ar.customVirtualCardLabel),
          (en.cardStatusActive, ar.cardStatusActive),
          (en.cardStatusFrozen, ar.cardStatusFrozen),
          (en.cardStatusClosed, ar.cardStatusClosed),
          (en.createNewCard, ar.createNewCard),
          (en.cardholderNameLabel, ar.cardholderNameLabel),
          (en.cardholderNameHint, ar.cardholderNameHint),
          (en.selectAccountLabel, ar.selectAccountLabel),
          (en.maxCustomCardsReached, ar.maxCustomCardsReached),
          (en.freezeCard, ar.freezeCard),
          (en.unfreezeCard, ar.unfreezeCard),
          (en.cardCreatedSuccess, ar.cardCreatedSuccess),
          (en.cardFrozenSuccess, ar.cardFrozenSuccess),
          (en.cardUnfrozenSuccess, ar.cardUnfrozenSuccess),
          (en.noCardsYet, ar.noCardsYet),
          (en.noActiveAccountForCard, ar.noActiveAccountForCard),
          (en.demoCardDisclaimer, ar.demoCardDisclaimer),
          (en.demoCvvLabel, ar.demoCvvLabel),
          (en.expiryLabel, ar.expiryLabel),
          (en.showCardDetails, ar.showCardDetails),
          (en.hideCardDetails, ar.hideCardDetails),
          (en.errorCardholderNameInvalid, ar.errorCardholderNameInvalid),
          (en.errorCardNotFound, ar.errorCardNotFound),
          (en.errorCardClosed, ar.errorCardClosed),
          (en.errorCardLoadFailed, ar.errorCardLoadFailed),
        ];

        for (final (enValue, arValue) in pairs) {
          expect(enValue.trim(), isNotEmpty);
          expect(arValue.trim(), isNotEmpty);
          expect(arValue, isNot(equals(enValue)));
        }
      },
    );
  });
}
