import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/entities/bank_account.dart';
import '../../core/domain/entities/bank_transaction.dart';
import '../../core/domain/entities/transaction_pagination.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../backend_mode.dart';
import 'banking_providers.dart';

/// Tracks authentication/session lifecycle transitions.
///
/// Bumping this epoch on login, authenticated registration, logout, or session
/// expiration invalidates all session-scoped account and transaction providers
/// so stale data can never leak across users or sessions.
class AuthSessionEpochNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void bump() {
    state = state + 1;
  }
}

/// Session epoch counter watched by account and transaction state providers.
final authSessionEpochProvider =
    NotifierProvider<AuthSessionEpochNotifier, int>(
      AuthSessionEpochNotifier.new,
    );

/// Immutable state for the authenticated user's primary bank account.
final class AccountDashboardState {
  final BankAccount? account;
  final bool isLoading;
  final bool isProvisioning;
  final bool hasNoAccount;
  final BankingFailure? failure;

  const AccountDashboardState({
    required this.account,
    required this.isLoading,
    required this.isProvisioning,
    required this.hasNoAccount,
    required this.failure,
  });

  const AccountDashboardState.idle()
    : account = null,
      isLoading = false,
      isProvisioning = false,
      hasNoAccount = false,
      failure = null;

  const AccountDashboardState.loading()
    : account = null,
      isLoading = true,
      isProvisioning = false,
      hasNoAccount = false,
      failure = null;

  const AccountDashboardState.loaded(BankAccount this.account)
    : isLoading = false,
      isProvisioning = false,
      hasNoAccount = false,
      failure = null;

  const AccountDashboardState.empty()
    : account = null,
      isLoading = false,
      isProvisioning = false,
      hasNoAccount = true,
      failure = null;

  const AccountDashboardState.error(BankingFailure this.failure)
    : account = null,
      isLoading = false,
      isProvisioning = false,
      hasNoAccount = false;

  AccountDashboardState copyWith({
    BankAccount? account,
    bool clearAccount = false,
    bool? isLoading,
    bool? isProvisioning,
    bool? hasNoAccount,
    BankingFailure? failure,
    bool clearFailure = false,
  }) {
    return AccountDashboardState(
      account: clearAccount ? null : (account ?? this.account),
      isLoading: isLoading ?? this.isLoading,
      isProvisioning: isProvisioning ?? this.isProvisioning,
      hasNoAccount: hasNoAccount ?? this.hasNoAccount,
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}

/// Manages loading, refreshing, and explicit primary-account provisioning
/// through [accountRepositoryProvider].
class AccountDashboardNotifier extends Notifier<AccountDashboardState> {
  int _requestId = 0;
  Future<void>? _inFlightLoad;

  @override
  AccountDashboardState build() {
    ref.watch(authSessionEpochProvider);
    ref.watch(backendModeProvider);
    ref.watch(accountRepositoryProvider);

    _requestId += 1;
    _inFlightLoad = null;

    Future<void>.microtask(() {
      if (ref.mounted) {
        unawaited(load());
      }
    });

    return const AccountDashboardState.loading();
  }

  /// Loads the authenticated user's primary account if not already in flight.
  Future<void> load() {
    final existing = _inFlightLoad;
    if (existing != null) {
      return existing;
    }
    final future = _fetchCurrentAccount(showLoadingSpinner: true);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Forces a fresh reload of the authenticated user's primary account.
  Future<void> refresh({bool showLoadingSpinner = false}) {
    final future = _fetchCurrentAccount(showLoadingSpinner: showLoadingSpinner);
    _inFlightLoad = future;
    return future.whenComplete(() {
      if (identical(_inFlightLoad, future)) {
        _inFlightLoad = null;
      }
    });
  }

  /// Explicitly clears account state and invalidates any in-flight request
  /// without triggering a refetch.
  void clear() {
    _requestId += 1;
    _inFlightLoad = null;
    if (!ref.mounted) {
      return;
    }
    state = const AccountDashboardState.idle();
  }

  /// Explicitly invokes the server-side idempotent primary account provisioning
  /// contract when the user has no provisioned account yet.
  Future<void> provisionPrimaryAccount({String currencyCode = 'USD'}) async {
    if (state.isProvisioning || state.isLoading) {
      return;
    }

    final requestId = ++_requestId;
    state = state.copyWith(isProvisioning: true, clearFailure: true);

    final result = await ref
        .read(accountRepositoryProvider)
        .provisionPrimaryAccount(currencyCode: currencyCode);

    if (!ref.mounted || requestId != _requestId) {
      return;
    }

    switch (result) {
      case Success<BankAccount>(:final value):
        state = AccountDashboardState.loaded(value);
      case Failure<BankAccount>(:final failure):
        state = state.copyWith(isProvisioning: false, failure: failure);
    }
  }

  Future<void> _fetchCurrentAccount({required bool showLoadingSpinner}) async {
    final requestId = ++_requestId;
    if (showLoadingSpinner) {
      state = const AccountDashboardState.loading();
    } else {
      state = state.copyWith(clearFailure: true);
    }

    final result = await ref
        .read(accountRepositoryProvider)
        .getCurrentAccount();

    if (!ref.mounted || requestId != _requestId) {
      return;
    }

    switch (result) {
      case Success<BankAccount?>(value: final loadedAccount):
        if (loadedAccount == null) {
          state = const AccountDashboardState.empty();
        } else {
          state = AccountDashboardState.loaded(loadedAccount);
        }
      case Failure<BankAccount?>(:final failure):
        state = AccountDashboardState.error(failure);
    }
  }
}

/// Auto-disposing Riverpod provider for the authenticated user's account state.
final accountDashboardProvider =
    NotifierProvider.autoDispose<
      AccountDashboardNotifier,
      AccountDashboardState
    >(AccountDashboardNotifier.new);

/// Immutable cursor-paginated transaction history state for the active account.
final class TransactionHistoryState {
  final String? accountId;
  final List<BankTransaction> items;
  final TransactionCursor? nextCursor;
  final bool hasMore;
  final bool isInitialLoading;
  final bool isLoadingMore;
  final BankingFailure? initialFailure;
  final BankingFailure? paginationFailure;

  const TransactionHistoryState({
    required this.accountId,
    required this.items,
    required this.nextCursor,
    required this.hasMore,
    required this.isInitialLoading,
    required this.isLoadingMore,
    required this.initialFailure,
    required this.paginationFailure,
  });

  const TransactionHistoryState.idle()
    : accountId = null,
      items = const <BankTransaction>[],
      nextCursor = null,
      hasMore = false,
      isInitialLoading = false,
      isLoadingMore = false,
      initialFailure = null,
      paginationFailure = null;

  const TransactionHistoryState.loading({required String this.accountId})
    : items = const <BankTransaction>[],
      nextCursor = null,
      hasMore = false,
      isInitialLoading = true,
      isLoadingMore = false,
      initialFailure = null,
      paginationFailure = null;

  TransactionHistoryState copyWith({
    String? accountId,
    List<BankTransaction>? items,
    TransactionCursor? nextCursor,
    bool clearNextCursor = false,
    bool? hasMore,
    bool? isInitialLoading,
    bool? isLoadingMore,
    BankingFailure? initialFailure,
    bool clearInitialFailure = false,
    BankingFailure? paginationFailure,
    bool clearPaginationFailure = false,
  }) {
    return TransactionHistoryState(
      accountId: accountId ?? this.accountId,
      items: items ?? this.items,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      hasMore: hasMore ?? this.hasMore,
      isInitialLoading: isInitialLoading ?? this.isInitialLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      initialFailure: clearInitialFailure
          ? null
          : (initialFailure ?? this.initialFailure),
      paginationFailure: clearPaginationFailure
          ? null
          : (paginationFailure ?? this.paginationFailure),
    );
  }
}

/// Manages keyset-paginated transaction history for the active account via
/// [transactionRepositoryProvider].
///
/// Deduplicates appended pages by transaction ID, prevents overlapping page
/// loads, and preserves already-loaded items when a subsequent page fails.
class TransactionHistoryNotifier extends Notifier<TransactionHistoryState> {
  int _requestId = 0;
  Future<void>? _inFlightFirstPage;
  Future<void>? _inFlightNextPage;

  @override
  TransactionHistoryState build() {
    ref.watch(authSessionEpochProvider);
    ref.watch(backendModeProvider);
    ref.watch(transactionRepositoryProvider);
    final activeAccountId = ref.watch(
      accountDashboardProvider.select((state) => state.account?.id),
    );

    _requestId += 1;
    _inFlightFirstPage = null;
    _inFlightNextPage = null;

    if (activeAccountId == null) {
      return const TransactionHistoryState.idle();
    }

    Future<void>.microtask(() {
      if (ref.mounted) {
        unawaited(_loadFirstPage(activeAccountId, showLoadingSpinner: true));
      }
    });

    return TransactionHistoryState.loading(accountId: activeAccountId);
  }

  /// Reloads the first page of transactions for the active account.
  Future<void> refresh({bool showLoadingSpinner = false}) {
    final activeAccountId = state.accountId;
    if (activeAccountId == null) {
      return Future<void>.value();
    }
    return _loadFirstPage(
      activeAccountId,
      showLoadingSpinner: showLoadingSpinner,
    );
  }

  /// Explicitly clears transaction history, cursor, and pagination flags,
  /// invalidating any in-flight requests without triggering a refetch.
  void clear() {
    _requestId += 1;
    _inFlightFirstPage = null;
    _inFlightNextPage = null;
    if (!ref.mounted) {
      return;
    }
    state = const TransactionHistoryState.idle();
  }

  /// Loads the next page using the current [TransactionCursor], if available
  /// and no request is currently in flight.
  Future<void> loadNextPage() {
    final activeAccountId = state.accountId;
    final cursor = state.nextCursor;
    if (activeAccountId == null ||
        cursor == null ||
        !state.hasMore ||
        state.isInitialLoading ||
        state.isLoadingMore ||
        _inFlightFirstPage != null ||
        _inFlightNextPage != null) {
      return _inFlightNextPage ?? Future<void>.value();
    }

    final future = _fetchNextPage(activeAccountId, cursor);
    _inFlightNextPage = future;
    return future.whenComplete(() {
      if (identical(_inFlightNextPage, future)) {
        _inFlightNextPage = null;
      }
    });
  }

  Future<void> _loadFirstPage(
    String accountId, {
    required bool showLoadingSpinner,
  }) {
    final requestId = ++_requestId;
    _inFlightNextPage = null;

    if (showLoadingSpinner) {
      state = TransactionHistoryState.loading(accountId: accountId);
    } else {
      state = state.copyWith(
        clearInitialFailure: true,
        clearPaginationFailure: true,
      );
    }

    final future = () async {
      final result = await ref
          .read(transactionRepositoryProvider)
          .getTransactionsPage(
            accountId: accountId,
            limit: TransactionRepository.defaultPageLimit,
          );

      if (!ref.mounted || requestId != _requestId) {
        return;
      }

      switch (result) {
        case Success<TransactionPage>(:final value):
          final deduped = _deduplicate(const <BankTransaction>[], value.items);
          state = TransactionHistoryState(
            accountId: accountId,
            items: deduped,
            nextCursor: value.nextCursor,
            hasMore: value.hasMore,
            isInitialLoading: false,
            isLoadingMore: false,
            initialFailure: null,
            paginationFailure: null,
          );
        case Failure<TransactionPage>(:final failure):
          state = TransactionHistoryState(
            accountId: accountId,
            items: const <BankTransaction>[],
            nextCursor: null,
            hasMore: false,
            isInitialLoading: false,
            isLoadingMore: false,
            initialFailure: failure,
            paginationFailure: null,
          );
      }
    }();

    _inFlightFirstPage = future;
    return future.whenComplete(() {
      if (identical(_inFlightFirstPage, future)) {
        _inFlightFirstPage = null;
      }
    });
  }

  Future<void> _fetchNextPage(
    String accountId,
    TransactionCursor cursor,
  ) async {
    final requestId = _requestId;
    state = state.copyWith(isLoadingMore: true, clearPaginationFailure: true);

    final result = await ref
        .read(transactionRepositoryProvider)
        .getTransactionsPage(
          accountId: accountId,
          limit: TransactionRepository.defaultPageLimit,
          cursor: cursor,
        );

    if (!ref.mounted || requestId != _requestId) {
      return;
    }

    switch (result) {
      case Success<TransactionPage>(:final value):
        final merged = _deduplicate(state.items, value.items);
        state = state.copyWith(
          items: merged,
          nextCursor: value.nextCursor,
          clearNextCursor: value.nextCursor == null,
          hasMore: value.hasMore,
          isLoadingMore: false,
          clearPaginationFailure: true,
        );
      case Failure<TransactionPage>(:final failure):
        // Preserve already-loaded items and cursor so the user can retry.
        state = state.copyWith(
          isLoadingMore: false,
          paginationFailure: failure,
        );
    }
  }

  static List<BankTransaction> _deduplicate(
    List<BankTransaction> existing,
    List<BankTransaction> incoming,
  ) {
    final seenIds = <String>{for (final tx in existing) tx.id};
    final result = <BankTransaction>[...existing];
    for (final tx in incoming) {
      if (seenIds.add(tx.id)) {
        result.add(tx);
      }
    }
    return List<BankTransaction>.unmodifiable(result);
  }
}

/// Auto-disposing Riverpod provider for paginated transaction history scoped
/// to the active authenticated account.
final transactionHistoryProvider =
    NotifierProvider.autoDispose<
      TransactionHistoryNotifier,
      TransactionHistoryState
    >(TransactionHistoryNotifier.new);

/// Immutable state for server-derived Admin capability discovery.
///
/// UI visibility derived from this state is strictly a presentation hint;
/// PostgreSQL RPC authorization remains the authoritative security boundary.
final class AdminCapabilityState {
  final bool isAdmin;
  final bool isLoading;
  final BankingFailure? failure;

  const AdminCapabilityState({
    required this.isAdmin,
    required this.isLoading,
    required this.failure,
  });

  const AdminCapabilityState.nonAdmin()
    : isAdmin = false,
      isLoading = false,
      failure = null;

  const AdminCapabilityState.loading()
    : isAdmin = false,
      isLoading = true,
      failure = null;

  const AdminCapabilityState.resolved(this.isAdmin)
    : isLoading = false,
      failure = null;

  const AdminCapabilityState.error(BankingFailure this.failure)
    : isAdmin = false,
      isLoading = false;
}

/// Resolves trusted server-derived Admin capability via
/// [AccountRepository.isCurrentUserAdmin] in Remote Mode and fails closed
/// (`isAdmin = false`) on Mock Mode, unauthenticated state, or RPC errors.
class AdminCapabilityNotifier extends Notifier<AdminCapabilityState> {
  int _requestId = 0;

  @override
  AdminCapabilityState build() {
    ref.watch(authSessionEpochProvider);
    final mode = ref.watch(backendModeProvider);
    ref.watch(accountRepositoryProvider);

    _requestId += 1;

    if (mode != BackendMode.remote) {
      return const AdminCapabilityState.nonAdmin();
    }

    final buildRequestId = _requestId;
    Future<void>.microtask(() {
      if (ref.mounted && buildRequestId == _requestId) {
        unawaited(_loadCapability(buildRequestId));
      }
    });

    return const AdminCapabilityState.loading();
  }

  /// Explicitly clears Admin capability state and invalidates any in-flight
  /// capability check without triggering a refetch.
  void clear() {
    _requestId += 1;
    if (!ref.mounted) {
      return;
    }
    state = const AdminCapabilityState.nonAdmin();
  }

  Future<void> _loadCapability(int requestId) async {
    final result = await ref
        .read(accountRepositoryProvider)
        .isCurrentUserAdmin();

    if (!ref.mounted || requestId != _requestId) {
      return;
    }

    switch (result) {
      case Success<bool>(:final value):
        state = AdminCapabilityState.resolved(value);
      case Failure<bool>(:final failure):
        state = AdminCapabilityState.error(failure);
    }
  }
}

/// Auto-disposing Riverpod provider exposing server-derived Admin capability.
final adminCapabilityProvider =
    NotifierProvider.autoDispose<AdminCapabilityNotifier, AdminCapabilityState>(
      AdminCapabilityNotifier.new,
    );
