import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/entities/bank_account.dart';
import '../../core/domain/entities/virtual_card.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import 'banking_providers.dart';
import 'dashboard_providers.dart';

/// Immutable state for the authenticated user's demonstrative virtual cards.
final class CardsState {
  /// Maximum number of non-closed (`active` or `frozen`) custom virtual cards
  /// allowed per user, matching the PostgreSQL and Mock backend limit.
  static const int maxCustomCards = 5;

  final List<VirtualCard> cards;
  final bool isLoading;
  final bool isCreating;
  final Set<String> updatingCardIds;
  final BankingFailure? failure;

  const CardsState({
    required this.cards,
    required this.isLoading,
    required this.isCreating,
    this.updatingCardIds = const <String>{},
    required this.failure,
  });

  const CardsState.idle()
    : cards = const <VirtualCard>[],
      isLoading = false,
      isCreating = false,
      updatingCardIds = const <String>{},
      failure = null;

  const CardsState.loading()
    : cards = const <VirtualCard>[],
      isLoading = true,
      isCreating = false,
      updatingCardIds = const <String>{},
      failure = null;

  CardsState.loaded(List<VirtualCard> cards)
    : cards = List<VirtualCard>.unmodifiable(cards),
      isLoading = false,
      isCreating = false,
      updatingCardIds = const <String>{},
      failure = null;

  const CardsState.error(BankingFailure this.failure)
    : cards = const <VirtualCard>[],
      isLoading = false,
      isCreating = false,
      updatingCardIds = const <String>{};

  /// The first card ID currently undergoing a status update, or `null` if none.
  String? get updatingCardId =>
      updatingCardIds.isEmpty ? null : updatingCardIds.first;

  /// The pre-created default virtual card, or `null` if not yet available.
  VirtualCard? get defaultCard {
    for (final card in cards) {
      if (card.kind == VirtualCardKind.defaultCard) {
        return card;
      }
    }
    return null;
  }

  /// All user-created custom virtual cards in display order.
  List<VirtualCard> get customCards => List<VirtualCard>.unmodifiable(
    cards.where((card) => card.kind == VirtualCardKind.custom),
  );

  /// Number of non-closed (`active` or `frozen`) custom virtual cards.
  int get nonClosedCustomCardCount => cards
      .where(
        (card) =>
            card.kind == VirtualCardKind.custom &&
            card.status != VirtualCardStatus.closed,
      )
      .length;

  /// Whether the user can create another custom virtual card under the 5-card
  /// non-closed cap.
  bool get canCreateCustomCard => nonClosedCustomCardCount < maxCustomCards;

  /// Whether [card] is eligible for freeze/unfreeze status toggling.
  bool canToggleStatus(VirtualCard card) =>
      card.status != VirtualCardStatus.closed &&
      !updatingCardIds.contains(card.id);

  /// Whether a status update is currently in flight for [cardId].
  bool isUpdatingCard(String cardId) => updatingCardIds.contains(cardId);

  /// Whether the card list is settled and empty with no error.
  bool get isEmpty => !isLoading && cards.isEmpty && failure == null;

  CardsState copyWith({
    List<VirtualCard>? cards,
    bool? isLoading,
    bool? isCreating,
    Set<String>? updatingCardIds,
    BankingFailure? failure,
    bool clearFailure = false,
  }) {
    return CardsState(
      cards: cards != null ? List<VirtualCard>.unmodifiable(cards) : this.cards,
      isLoading: isLoading ?? this.isLoading,
      isCreating: isCreating ?? this.isCreating,
      updatingCardIds: updatingCardIds != null
          ? Set<String>.unmodifiable(updatingCardIds)
          : this.updatingCardIds,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}

/// Manages loading, refreshing, creating, and freezing/unfreezing virtual cards
/// via [cardRepositoryProvider].
///
/// Automatically resets and reloads when [authSessionEpochProvider],
/// [backendModeProvider], or the primary account ID in
/// [accountDashboardProvider] changes, and ignores stale async responses.
class CardsNotifier extends Notifier<CardsState> {
  int _lifecycleGeneration = 0;
  int _readRequestId = 0;
  int _mutationRevision = 0;
  Future<void>? _inFlightLoad;

  @override
  CardsState build() {
    ref.watch(authSessionEpochProvider);
    ref.watch(backendModeProvider);
    ref.watch(cardRepositoryProvider);
    final activeAccountId = ref.watch(
      accountDashboardProvider.select((state) => state.account?.id),
    );

    _lifecycleGeneration += 1;
    _readRequestId += 1;
    _inFlightLoad = null;

    if (activeAccountId == null) {
      return const CardsState.idle();
    }

    Future<void>.microtask(() {
      if (ref.mounted) {
        unawaited(load());
      }
    });

    return const CardsState.loading();
  }

  /// Loads the authenticated user's virtual cards if not already in flight.
  Future<void> load() {
    final existing = _inFlightLoad;
    if (existing != null) {
      return existing;
    }
    final future = _fetchCards(showLoadingSpinner: true);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Forces a fresh reload of the authenticated user's virtual cards.
  Future<void> refresh({bool showLoadingSpinner = false}) {
    final future = _fetchCards(showLoadingSpinner: showLoadingSpinner);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Creates a new custom virtual card with caller-supplied [idempotencyKey].
  ///
  /// Rejects duplicate concurrent submissions while a creation is in flight.
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    if (state.isCreating) {
      return const Failure<VirtualCard>(
        ConflictFailure(
          resource: 'create_virtual_card',
          code: 'submission_in_progress',
        ),
      );
    }

    final generation = _lifecycleGeneration;
    final sessionEpoch = ref.read(authSessionEpochProvider);
    state = state.copyWith(isCreating: true, clearFailure: true);

    var settled = false;
    try {
      final result = await ref
          .read(cardRepositoryProvider)
          .createCustomCard(
            accountId: accountId,
            cardholderName: cardholderName,
            idempotencyKey: idempotencyKey,
          );

      if (!ref.mounted ||
          generation != _lifecycleGeneration ||
          ref.read(authSessionEpochProvider) != sessionEpoch) {
        return result;
      }

      settled = true;
      switch (result) {
        case Success<VirtualCard>(:final value):
          _mutationRevision += 1;
          final merged = _upsertSorted(state.cards, value);
          state = state.copyWith(
            cards: merged,
            isCreating: false,
            clearFailure: true,
          );
        case Failure<VirtualCard>(:final failure):
          state = state.copyWith(isCreating: false, failure: failure);
      }
      return result;
    } finally {
      if (!settled &&
          ref.mounted &&
          generation == _lifecycleGeneration &&
          ref.read(authSessionEpochProvider) == sessionEpoch &&
          state.isCreating) {
        state = state.copyWith(isCreating: false);
      }
    }
  }

  /// Freezes or unfreezes an owned virtual card using [idempotencyKey].
  ///
  /// Rejects duplicate concurrent toggles for the same [cardId] while allowing
  /// independent mutations on different cards.
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) async {
    if (state.updatingCardIds.contains(cardId)) {
      return const Failure<VirtualCard>(
        ConflictFailure(
          resource: 'set_virtual_card_status',
          code: 'submission_in_progress',
        ),
      );
    }

    final generation = _lifecycleGeneration;
    final sessionEpoch = ref.read(authSessionEpochProvider);
    state = state.copyWith(
      updatingCardIds: <String>{...state.updatingCardIds, cardId},
      clearFailure: true,
    );

    var settled = false;
    try {
      final result = await ref
          .read(cardRepositoryProvider)
          .setCardStatus(
            cardId: cardId,
            status: status,
            idempotencyKey: idempotencyKey,
          );

      if (!ref.mounted ||
          generation != _lifecycleGeneration ||
          ref.read(authSessionEpochProvider) != sessionEpoch) {
        return result;
      }

      settled = true;
      final remainingUpdating = Set<String>.of(state.updatingCardIds)
        ..remove(cardId);
      switch (result) {
        case Success<VirtualCard>(:final value):
          _mutationRevision += 1;
          final merged = _upsertSorted(state.cards, value);
          state = state.copyWith(
            cards: merged,
            updatingCardIds: remainingUpdating,
            clearFailure: true,
          );
        case Failure<VirtualCard>(:final failure):
          state = state.copyWith(
            updatingCardIds: remainingUpdating,
            failure: failure,
          );
      }
      return result;
    } finally {
      if (!settled &&
          ref.mounted &&
          generation == _lifecycleGeneration &&
          ref.read(authSessionEpochProvider) == sessionEpoch &&
          state.updatingCardIds.contains(cardId)) {
        final remainingUpdating = Set<String>.of(state.updatingCardIds)
          ..remove(cardId);
        state = state.copyWith(updatingCardIds: remainingUpdating);
      }
    }
  }

  /// Explicitly clears virtual cards state and invalidates any in-flight
  /// requests (used on logout / session expiration).
  void clear() {
    _lifecycleGeneration += 1;
    _readRequestId += 1;
    _inFlightLoad = null;
    if (!ref.mounted) {
      return;
    }
    state = const CardsState.idle();
  }

  Future<void> _fetchCards({required bool showLoadingSpinner}) async {
    final generation = _lifecycleGeneration;
    final sessionEpoch = ref.read(authSessionEpochProvider);
    final readRequestId = ++_readRequestId;
    final startMutationRevision = _mutationRevision;

    state = state.copyWith(
      isLoading: showLoadingSpinner ? true : state.isLoading,
      clearFailure: true,
    );

    final result = await ref.read(cardRepositoryProvider).getCards();

    if (!ref.mounted ||
        generation != _lifecycleGeneration ||
        ref.read(authSessionEpochProvider) != sessionEpoch ||
        readRequestId != _readRequestId) {
      return;
    }

    if (_mutationRevision != startMutationRevision) {
      if (state.isLoading) {
        state = state.copyWith(isLoading: false);
      }
      return;
    }

    switch (result) {
      case Success<List<VirtualCard>>(:final value):
        state = state.copyWith(
          cards: _sortCards(value),
          isLoading: false,
          clearFailure: true,
        );
      case Failure<List<VirtualCard>>(:final failure):
        state = state.copyWith(isLoading: false, failure: failure);
    }
  }

  static List<VirtualCard> _upsertSorted(
    List<VirtualCard> existing,
    VirtualCard incoming,
  ) {
    final byId = <String, VirtualCard>{
      for (final card in existing) card.id: card,
    };
    byId[incoming.id] = incoming;
    return _sortCards(byId.values);
  }

  static List<VirtualCard> _sortCards(Iterable<VirtualCard> cards) {
    final sorted = cards.toList(growable: false)
      ..sort((a, b) {
        final timeCmp = a.createdAt.compareTo(b.createdAt);
        if (timeCmp != 0) return timeCmp;
        return a.id.compareTo(b.id);
      });
    return List<VirtualCard>.unmodifiable(sorted);
  }
}

/// Auto-disposing Riverpod provider for the authenticated user's virtual cards.
final cardsProvider = NotifierProvider.autoDispose<CardsNotifier, CardsState>(
  CardsNotifier.new,
);

/// Immutable state exposing the authenticated user's active owned bank
/// accounts for virtual card creation, with the primary account preselected.
final class ActiveAccountsState {
  final List<BankAccount> accounts;
  final String? defaultSelectedAccountId;
  final bool isLoading;
  final BankingFailure? failure;

  const ActiveAccountsState({
    required this.accounts,
    required this.defaultSelectedAccountId,
    required this.isLoading,
    required this.failure,
  });

  const ActiveAccountsState.idle()
    : accounts = const <BankAccount>[],
      defaultSelectedAccountId = null,
      isLoading = false,
      failure = null;

  const ActiveAccountsState.loading()
    : accounts = const <BankAccount>[],
      defaultSelectedAccountId = null,
      isLoading = true,
      failure = null;

  ActiveAccountsState.loaded({
    required List<BankAccount> accounts,
    required this.defaultSelectedAccountId,
  }) : accounts = List<BankAccount>.unmodifiable(accounts),
       isLoading = false,
       failure = null;

  const ActiveAccountsState.error(BankingFailure this.failure)
    : accounts = const <BankAccount>[],
      defaultSelectedAccountId = null,
      isLoading = false;

  /// Whether at least one active bank account is available for card linking.
  bool get hasActiveAccounts => accounts.isNotEmpty;
}

/// Loads all owned accounts via [accountRepositoryProvider.getAccounts()],
/// filters strictly to [BankAccountStatus.active], and preselects the user's
/// primary account when active.
class ActiveAccountsNotifier extends Notifier<ActiveAccountsState> {
  int _requestId = 0;
  Future<void>? _inFlightLoad;

  @override
  ActiveAccountsState build() {
    ref.watch(authSessionEpochProvider);
    ref.watch(backendModeProvider);
    ref.watch(accountRepositoryProvider);
    final primaryAccountId = ref.watch(
      accountDashboardProvider.select((state) => state.account?.id),
    );

    _requestId += 1;
    _inFlightLoad = null;

    if (primaryAccountId == null) {
      return const ActiveAccountsState.idle();
    }

    Future<void>.microtask(() {
      if (ref.mounted) {
        unawaited(load());
      }
    });

    return const ActiveAccountsState.loading();
  }

  /// Loads active owned accounts if not already in flight.
  Future<void> load() {
    final existing = _inFlightLoad;
    if (existing != null) {
      return existing;
    }
    final future = _fetchAccounts(showLoadingSpinner: true);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Forces a fresh reload of active owned accounts.
  Future<void> refresh({bool showLoadingSpinner = false}) {
    final future = _fetchAccounts(showLoadingSpinner: showLoadingSpinner);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Explicitly clears active accounts state and invalidates in-flight loads.
  void clear() {
    _requestId += 1;
    _inFlightLoad = null;
    if (!ref.mounted) {
      return;
    }
    state = const ActiveAccountsState.idle();
  }

  Future<void> _fetchAccounts({required bool showLoadingSpinner}) async {
    final sessionEpoch = ref.read(authSessionEpochProvider);
    final requestId = ++_requestId;

    if (showLoadingSpinner) {
      state = const ActiveAccountsState.loading();
    }

    final result = await ref.read(accountRepositoryProvider).getAccounts();

    if (!ref.mounted ||
        requestId != _requestId ||
        ref.read(authSessionEpochProvider) != sessionEpoch) {
      return;
    }

    switch (result) {
      case Success<List<BankAccount>>(:final value):
        final activeAccounts = value
            .where((account) => account.status == BankAccountStatus.active)
            .toList(growable: false);
        final primaryId = ref.read(accountDashboardProvider).account?.id;
        String? selectedId;
        if (primaryId != null &&
            activeAccounts.any((account) => account.id == primaryId)) {
          selectedId = primaryId;
        } else if (activeAccounts.isNotEmpty) {
          selectedId = activeAccounts.first.id;
        }
        state = ActiveAccountsState.loaded(
          accounts: activeAccounts,
          defaultSelectedAccountId: selectedId,
        );
      case Failure<List<BankAccount>>(:final failure):
        state = ActiveAccountsState.error(failure);
    }
  }
}

/// Auto-disposing Riverpod provider exposing active owned bank accounts for
/// virtual card creation.
final activeAccountsProvider =
    NotifierProvider.autoDispose<ActiveAccountsNotifier, ActiveAccountsState>(
      ActiveAccountsNotifier.new,
    );
