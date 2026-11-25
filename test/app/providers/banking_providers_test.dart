import 'dart:typed_data';

import 'package:bank_systm/app/backend_mode.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/domain/repositories/account_repository.dart';
import 'package:bank_systm/core/domain/repositories/auth_repository.dart';
import 'package:bank_systm/core/domain/repositories/transaction_repository.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:bank_systm/data/mock_backend/mock_banking_api.dart';
import 'package:bank_systm/data/repositories/mock_account_repository.dart';
import 'package:bank_systm/data/repositories/mock_auth_repository.dart';
import 'package:bank_systm/data/repositories/mock_transaction_repository.dart';
import 'package:bank_systm/data/repositories/supabase_account_repository.dart';
import 'package:bank_systm/data/repositories/supabase_auth_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

class _FakeAuthRepository implements AuthRepository {
  @override
  Future<Result<bool>> hasRegisteredUsers() async => const Success<bool>(true);

  @override
  Future<Result<User?>> getCurrentUser() async =>
      Success<User?>(User(id: 'fake-usr', username: 'FakeUser'));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAccountRepository implements AccountRepository {
  @override
  Future<Result<BankAccount?>> getCurrentAccount() async =>
      Success<BankAccount?>(
        BankAccount(
          id: 'NB-FAKE',
          ownerUserId: 'fake-usr',
          accountNumber: 'NB-FAKE',
          balance: Money.fromMinorUnits(77700, currencyCode: 'USD'),
        ),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeTransactionRepository implements TransactionRepository {
  @override
  Future<Result<List<BankTransaction>>> getTransactions({
    required String accountId,
  }) async => Success<List<BankTransaction>>(<BankTransaction>[
    BankTransaction(
      id: 'tx-fake',
      accountId: accountId,
      type: BankTransactionType.deposit,
      amount: Money.fromMinorUnits(77700, currencyCode: 'USD'),
      createdAt: DateTime.utc(2026, 11, 19, 12, 0),
      description: 'Fake transaction',
    ),
  ]);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const boxName = 'banking_providers_test_box';
  late Box<Map> box;
  late MockBankConfig config;
  late MockBankStore store;
  late MockBankingApi api;

  Money usd(int minorUnits) =>
      Money.fromMinorUnits(minorUnits, currencyCode: 'USD');

  setUp(() async {
    await Hive.close();
    box = await Hive.openBox<Map>(boxName, bytes: Uint8List(0));
    config = MockBankConfig(
      currencyCode: 'USD',
      initialUserBalance: usd(500000),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: usd(100000),
    );
    store = MockBankStore(box: box, config: config);
    var accountSeq = 200001;
    var entitySeq = 0;
    api = MockBankingApi(
      store: store,
      clock: () => DateTime.utc(2026, 11, 19, 15, 0),
      accountIdGenerator: () => 'NB-${accountSeq++}',
      idGenerator: (prefix) => '$prefix-${++entitySeq}',
    );
  });

  tearDown(() async {
    if (Hive.isBoxOpen(boxName)) {
      await box.clear();
      await box.close();
    }
    await Hive.close();
  });

  group('banking_providers', () {
    test(
      'A. mockBankingApiProvider throws a clear UnimplementedError when not overridden',
      () {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        expect(
          () => container.read(mockBankingApiProvider),
          throwsA(
            predicate<Object>(
              (error) =>
                  error is UnimplementedError ||
                  error.toString().contains('UnimplementedError'),
              'an UnimplementedError (or ProviderException wrapping UnimplementedError)',
            ),
          ),
        );
      },
    );

    test(
      'B. each repository provider returns its concrete implementation while exposing the abstract contract type',
      () async {
        await api.initialize();
        final container = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        expect(authRepositoryProvider, isA<Provider<AuthRepository>>());
        expect(accountRepositoryProvider, isA<Provider<AccountRepository>>());
        expect(
          transactionRepositoryProvider,
          isA<Provider<TransactionRepository>>(),
        );

        final AuthRepository authRepository = container.read(
          authRepositoryProvider,
        );
        final AccountRepository accountRepository = container.read(
          accountRepositoryProvider,
        );
        final TransactionRepository transactionRepository = container.read(
          transactionRepositoryProvider,
        );

        expect(authRepository, isA<MockAuthRepository>());
        expect(accountRepository, isA<MockAccountRepository>());
        expect(transactionRepository, isA<MockTransactionRepository>());
      },
    );

    test(
      'C. all three repositories share the exact same MockBankingApi instance and state',
      () async {
        await api.initialize();
        final container = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        expect(identical(container.read(mockBankingApiProvider), api), isTrue);

        final authRepository = container.read(authRepositoryProvider);
        final accountRepository = container.read(accountRepositoryProvider);
        final transactionRepository = container.read(
          transactionRepositoryProvider,
        );

        final registerResult = await authRepository.register(
          email: 'alice@example.com',
          username: 'Alice',
          password: 'secret123',
        );
        expect(registerResult, isA<Success<RegistrationResult>>());

        // AccountRepository observes the session and account created via AuthRepository.
        final accountAfterRegister =
            (await accountRepository.getCurrentAccount()).valueOrNull!;
        expect(accountAfterRegister.id, 'NB-200001');
        expect(accountAfterRegister.balance, usd(500000));

        final depositResult = await accountRepository.deposit(
          amount: usd(25000),
          idempotencyKey: 'prov-dep-1',
        );
        expect(depositResult.valueOrNull!.balance, usd(525000));

        final transferResult = await accountRepository.transfer(
          recipientAccountId: 'NB-100001',
          amount: usd(10000),
          idempotencyKey: 'prov-trf-1',
        );
        expect(transferResult, isA<Success<TransferReceipt>>());

        // TransactionRepository observes the transactions created via AccountRepository.
        final transactions = (await transactionRepository.getTransactions(
          accountId: accountAfterRegister.id,
        )).valueOrNull!;
        expect(transactions, hasLength(2));
        expect(
          transactions.map((tx) => tx.type).toList(),
          equals([
            BankTransactionType.transferDebit,
            BankTransactionType.deposit,
          ]),
        );
      },
    );

    test(
      'D. repository providers do not initialize an uninitialized MockBankingApi automatically',
      () async {
        // Note: api.initialize() is intentionally NOT called here.
        final container = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        final authRepository = container.read(authRepositoryProvider);
        final accountRepository = container.read(accountRepositoryProvider);
        final transactionRepository = container.read(
          transactionRepositoryProvider,
        );

        final hasUsersResult = await authRepository.hasRegisteredUsers();
        final currentAccountResult = await accountRepository
            .getCurrentAccount();
        final transactionsResult = await transactionRepository.getTransactions(
          accountId: 'NB-100001',
        );

        expect(
          hasUsersResult.failureOrNull,
          isA<StorageFailure>().having(
            (f) => f.cause,
            'cause',
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'not_initialized',
            ),
          ),
        );
        expect(currentAccountResult.failureOrNull, isA<StorageFailure>());
        expect(transactionsResult.failureOrNull, isA<StorageFailure>());
        expect(box.containsKey(MockBankStore.stateKey), isFalse);
      },
    );

    test(
      'E. individual repository providers can be overridden with lightweight fake repositories',
      () async {
        final fakeAuth = _FakeAuthRepository();
        final fakeAccount = _FakeAccountRepository();
        final fakeTransaction = _FakeTransactionRepository();

        final container = ProviderContainer(
          overrides: [
            authRepositoryProvider.overrideWithValue(fakeAuth),
            accountRepositoryProvider.overrideWithValue(fakeAccount),
            transactionRepositoryProvider.overrideWithValue(fakeTransaction),
          ],
        );
        addTearDown(container.dispose);

        final authRepo = container.read(authRepositoryProvider);
        final accountRepo = container.read(accountRepositoryProvider);
        final txRepo = container.read(transactionRepositoryProvider);

        expect(identical(authRepo, fakeAuth), isTrue);
        expect(identical(accountRepo, fakeAccount), isTrue);
        expect(identical(txRepo, fakeTransaction), isTrue);

        expect(
          (await authRepo.getCurrentUser()).valueOrNull?.username,
          'FakeUser',
        );
        expect(
          (await accountRepo.getCurrentAccount()).valueOrNull?.balance,
          usd(77700),
        );
        expect(
          (await txRepo.getTransactions(accountId: 'NB-FAKE')).valueOrNull,
          hasLength(1),
        );
      },
    );

    test(
      'F. BackendMode.remote resolves SupabaseAuthRepository and SupabaseAccountRepository via supabaseClientProvider and keeps transactionRepositoryProvider unimplemented without touching mockBankingApiProvider',
      () {
        final fakeClient = SupabaseClient(
          'https://demo-project.supabase.co',
          'sb_publishable_demo_key_123',
        );
        addTearDown(fakeClient.dispose);

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            supabaseClientProvider.overrideWithValue(fakeClient),
          ],
        );
        addTearDown(container.dispose);

        expect(container.read(backendModeProvider), BackendMode.remote);
        expect(
          container.read(authRepositoryProvider),
          isA<SupabaseAuthRepository>(),
        );
        expect(
          container.read(accountRepositoryProvider),
          isA<SupabaseAccountRepository>(),
        );

        expect(
          () => container.read(transactionRepositoryProvider),
          throwsA(
            predicate<Object>(
              (error) =>
                  error is RemoteBackendUnavailableException ||
                  error.toString().contains(
                    'RemoteBackendUnavailableException',
                  ),
              'a RemoteBackendUnavailableException',
            ),
          ),
        );
      },
    );

    test(
      'F2. BackendMode.remote authRepositoryProvider fails explicitly without supabaseClientProvider override instead of falling back to Mock',
      () {
        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
          ],
        );
        addTearDown(container.dispose);

        expect(
          () => container.read(authRepositoryProvider),
          throwsA(
            predicate<Object>(
              (error) =>
                  error is UnimplementedError ||
                  error.toString().contains('UnimplementedError'),
              'an UnimplementedError',
            ),
          ),
        );
      },
    );

    test(
      'G. BackendMode.remote supports explicit repository overrides without mockBankingApiProvider',
      () async {
        final fakeAuth = _FakeAuthRepository();
        final fakeAccount = _FakeAccountRepository();
        final fakeTransaction = _FakeTransactionRepository();

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            authRepositoryProvider.overrideWithValue(fakeAuth),
            accountRepositoryProvider.overrideWithValue(fakeAccount),
            transactionRepositoryProvider.overrideWithValue(fakeTransaction),
          ],
        );
        addTearDown(container.dispose);

        expect(
          identical(container.read(authRepositoryProvider), fakeAuth),
          isTrue,
        );
        expect(
          identical(container.read(accountRepositoryProvider), fakeAccount),
          isTrue,
        );
        expect(
          identical(
            container.read(transactionRepositoryProvider),
            fakeTransaction,
          ),
          isTrue,
        );
      },
    );

    test(
      'H. supabaseClientProvider throws UnimplementedError without a Remote override',
      () {
        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
          ],
        );
        addTearDown(container.dispose);

        expect(
          () => container.read(supabaseClientProvider),
          throwsA(
            predicate<Object>(
              (error) =>
                  error is UnimplementedError ||
                  error.toString().contains('UnimplementedError'),
              'an UnimplementedError',
            ),
          ),
        );
      },
    );

    test(
      'I. supabaseClientProvider resolves in BackendMode.remote without touching mockBankingApiProvider',
      () {
        final fakeClient = SupabaseClient(
          'https://demo-project.supabase.co',
          'sb_publishable_demo_key_123',
        );
        addTearDown(fakeClient.dispose);

        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.remote),
            supabaseClientProvider.overrideWithValue(fakeClient),
          ],
        );
        addTearDown(container.dispose);

        expect(
          identical(container.read(supabaseClientProvider), fakeClient),
          isTrue,
        );
      },
    );

    test(
      'J. BackendMode.mock resolves MockAuthRepository without reading or requiring supabaseClientProvider',
      () async {
        await api.initialize();
        final container = ProviderContainer(
          overrides: [
            backendModeProvider.overrideWithValue(BackendMode.mock),
            mockBankingApiProvider.overrideWithValue(api),
            supabaseClientProvider.overrideWith(
              (ref) => throw StateError(
                'Mock Mode must never read supabaseClientProvider',
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        expect(
          container.read(authRepositoryProvider),
          isA<MockAuthRepository>(),
        );
        expect(
          container.read(accountRepositoryProvider),
          isA<MockAccountRepository>(),
        );
      },
    );
  });
}
