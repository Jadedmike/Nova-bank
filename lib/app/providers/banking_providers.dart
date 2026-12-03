import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/domain/repositories/account_repository.dart';
import '../../core/domain/repositories/auth_repository.dart';
import '../../core/domain/repositories/card_repository.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../data/mock_backend/mock_banking_api.dart';
import '../../data/remote/datasources/supabase_account_datasource.dart';
import '../../data/remote/datasources/supabase_auth_datasource.dart';
import '../../data/remote/datasources/supabase_card_datasource.dart';
import '../../data/remote/datasources/supabase_transaction_datasource.dart';
import '../../data/repositories/mock_account_repository.dart';
import '../../data/repositories/mock_auth_repository.dart';
import '../../data/repositories/mock_card_repository.dart';
import '../../data/repositories/mock_transaction_repository.dart';
import '../../data/repositories/supabase_account_repository.dart';
import '../../data/repositories/supabase_auth_repository.dart';
import '../../data/repositories/supabase_card_repository.dart';
import '../../data/repositories/supabase_transaction_repository.dart';
import '../backend_mode.dart';

/// Explicitly selected [BackendMode] for the application [ProviderScope].
///
/// Defaults to [BackendMode.mock] and must be overridden at startup when
/// booting a specific mode.
final backendModeProvider = Provider<BackendMode>((ref) {
  return BackendMode.mock;
});

/// Provides the single shared [MockBankingApi] instance for the application.
///
/// The injected [MockBankingApi] must already have completed
/// [MockBankingApi.initialize] before repository operations are invoked. This
/// provider must be overridden at the root [ProviderScope] (or test
/// [ProviderContainer]) and throws an [UnimplementedError] if read without an
/// override.
final mockBankingApiProvider = Provider<MockBankingApi>((ref) {
  throw UnimplementedError(
    'mockBankingApiProvider must be overridden with an already-initialized '
    'MockBankingApi instance.',
  );
});

/// Provides the initialized [SupabaseClient] instance for [BackendMode.remote].
///
/// Must be overridden at the root [ProviderScope] when running in Remote Mode
/// and throws an [UnimplementedError] if accessed without an override.
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  throw UnimplementedError(
    'supabaseClientProvider must be overridden with an initialized '
    'SupabaseClient instance in BackendMode.remote.',
  );
});

/// Provides [SupabaseAuthDataSource] using the injected [supabaseClientProvider].
final supabaseAuthDataSourceProvider = Provider<SupabaseAuthDataSource>((ref) {
  return SupabaseAuthDataSource(client: ref.watch(supabaseClientProvider));
});

/// Provides [SupabaseAccountDataSource] using the injected [supabaseClientProvider].
final supabaseAccountDataSourceProvider = Provider<SupabaseAccountDataSource>((
  ref,
) {
  return SupabaseAccountDataSource(client: ref.watch(supabaseClientProvider));
});

/// Provides [SupabaseTransactionDataSource] using the injected [supabaseClientProvider].
final supabaseTransactionDataSourceProvider =
    Provider<SupabaseTransactionDataSource>((ref) {
      return SupabaseTransactionDataSource(
        client: ref.watch(supabaseClientProvider),
      );
    });

/// Provides [SupabaseCardDataSource] using the injected [supabaseClientProvider].
final supabaseCardDataSourceProvider = Provider<SupabaseCardDataSource>((ref) {
  return SupabaseCardDataSource(client: ref.watch(supabaseClientProvider));
});

/// Provides [AuthRepository] for the active [backendModeProvider].
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  switch (ref.watch(backendModeProvider)) {
    case BackendMode.mock:
      return MockAuthRepository(api: ref.watch(mockBankingApiProvider));
    case BackendMode.remote:
      return SupabaseAuthRepository(
        dataSource: ref.watch(supabaseAuthDataSourceProvider),
      );
  }
});

/// Provides [AccountRepository] for the active [backendModeProvider].
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  switch (ref.watch(backendModeProvider)) {
    case BackendMode.mock:
      return MockAccountRepository(api: ref.watch(mockBankingApiProvider));
    case BackendMode.remote:
      return SupabaseAccountRepository(
        dataSource: ref.watch(supabaseAccountDataSourceProvider),
      );
  }
});

/// Provides [TransactionRepository] for the active [backendModeProvider].
final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  switch (ref.watch(backendModeProvider)) {
    case BackendMode.mock:
      return MockTransactionRepository(api: ref.watch(mockBankingApiProvider));
    case BackendMode.remote:
      return SupabaseTransactionRepository(
        dataSource: ref.watch(supabaseTransactionDataSourceProvider),
      );
  }
});

/// Provides [CardRepository] for the active [backendModeProvider].
final cardRepositoryProvider = Provider<CardRepository>((ref) {
  switch (ref.watch(backendModeProvider)) {
    case BackendMode.mock:
      return MockCardRepository(api: ref.watch(mockBankingApiProvider));
    case BackendMode.remote:
      return SupabaseCardRepository(
        dataSource: ref.watch(supabaseCardDataSourceProvider),
      );
  }
});
