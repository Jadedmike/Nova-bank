import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/domain/repositories/account_repository.dart';
import '../../core/domain/repositories/auth_repository.dart';
import '../../core/domain/repositories/transaction_repository.dart';
import '../../data/mock_backend/mock_banking_api.dart';
import '../../data/repositories/mock_account_repository.dart';
import '../../data/repositories/mock_auth_repository.dart';
import '../../data/repositories/mock_transaction_repository.dart';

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

/// Provides [AuthRepository] backed by the shared [MockBankingApi] from
/// [mockBankingApiProvider].
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  final api = ref.watch(mockBankingApiProvider);
  return MockAuthRepository(api: api);
});

/// Provides [AccountRepository] backed by the shared [MockBankingApi] from
/// [mockBankingApiProvider].
final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  final api = ref.watch(mockBankingApiProvider);
  return MockAccountRepository(api: api);
});

/// Provides [TransactionRepository] backed by the shared [MockBankingApi] from
/// [mockBankingApiProvider].
final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  final api = ref.watch(mockBankingApiProvider);
  return MockTransactionRepository(api: api);
});
