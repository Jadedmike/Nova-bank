import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:bank_systm/core/domain/entities/admin_deposit_receipt.dart';
import 'package:bank_systm/core/domain/entities/bank_account.dart';
import 'package:bank_systm/core/domain/entities/bank_transaction.dart';
import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/transaction_pagination.dart';
import 'package:bank_systm/core/domain/entities/transfer_receipt.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/remote/datasources/supabase_account_datasource.dart';
import 'package:bank_systm/data/remote/datasources/supabase_auth_datasource.dart';
import 'package:bank_systm/data/remote/datasources/supabase_transaction_datasource.dart';
import 'package:bank_systm/data/repositories/supabase_account_repository.dart';
import 'package:bank_systm/data/repositories/supabase_auth_repository.dart';
import 'package:bank_systm/data/repositories/supabase_transaction_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

const bool _runLocalE2e = bool.fromEnvironment(
  'NOVA_BANK_RUN_LOCAL_E2E',
  defaultValue: false,
);

const String _definedSupabaseUrl = String.fromEnvironment(
  'NOVA_BANK_LOCAL_SUPABASE_URL',
  defaultValue: '',
);

const String _definedPublishableKey = String.fromEnvironment(
  'NOVA_BANK_LOCAL_SUPABASE_PUBLISHABLE_KEY',
  defaultValue: '',
);

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);

final Random _random = Random.secure();

String _uuidV4() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

final class _LocalSupabaseEnv {
  final String url;
  final String publishableKey;

  const _LocalSupabaseEnv({required this.url, required this.publishableKey});

  static Future<_LocalSupabaseEnv> resolve() async {
    var url = _definedSupabaseUrl.trim();
    if (url.isEmpty) {
      url = Platform.environment['NOVA_BANK_LOCAL_SUPABASE_URL']?.trim() ?? '';
    }

    var key = _definedPublishableKey.trim();
    if (key.isEmpty) {
      key =
          Platform.environment['NOVA_BANK_LOCAL_SUPABASE_PUBLISHABLE_KEY']
              ?.trim() ??
          '';
    }

    if (url.isEmpty || key.isEmpty) {
      final result = await Process.run('npx', <String>[
        'supabase',
        'status',
        '--output',
        'json',
      ], runInShell: true);
      if (result.exitCode != 0) {
        throw StateError(
          'Local Supabase stack is not running or `npx supabase status` failed '
          '(exit ${result.exitCode}).',
        );
      }

      final rawOutput = result.stdout.toString();
      final jsonStart = rawOutput.indexOf('{');
      final jsonEnd = rawOutput.lastIndexOf('}');
      if (jsonStart < 0 || jsonEnd <= jsonStart) {
        throw StateError(
          'Could not parse JSON output from `npx supabase status --output json`.',
        );
      }

      final decoded =
          jsonDecode(rawOutput.substring(jsonStart, jsonEnd + 1))
              as Map<String, dynamic>;
      if (url.isEmpty) {
        url = (decoded['API_URL'] as String?)?.trim() ?? '';
      }
      if (key.isEmpty) {
        key =
            (decoded['PUBLISHABLE_KEY'] as String?)?.trim() ??
            (decoded['ANON_KEY'] as String?)?.trim() ??
            '';
      }
    }

    if (url.isEmpty || key.isEmpty) {
      throw StateError(
        'Missing local Supabase API URL or publishable key. Start local '
        'Supabase (`npx supabase start`) before running local E2E tests.',
      );
    }

    final validatedUri = validateLocalUrl(url);
    return _LocalSupabaseEnv(url: validatedUri.toString(), publishableKey: key);
  }

  /// Validates that [rawUrl] is an absolute HTTP/HTTPS URI targeting strictly
  /// `localhost` or `127.0.0.1`, with no embedded credentials, query, or
  /// fragment. Never echoes the supplied URL or credentials in thrown errors.
  static Uri validateLocalUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw StateError(
        'Invalid local Supabase URL: empty or missing endpoint.',
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.isAbsolute || !uri.hasAuthority) {
      throw StateError(
        'Invalid local Supabase URL: malformed or non-absolute URI.',
      );
    }

    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw StateError(
        'Refusing local E2E target: unsupported URI scheme (expected http or https).',
      );
    }

    if (uri.userInfo.isNotEmpty) {
      throw StateError(
        'Refusing local E2E target: embedded URI credentials are not allowed.',
      );
    }

    final host = uri.host.toLowerCase();
    if (host != '127.0.0.1' && host != 'localhost') {
      throw StateError(
        'Refusing local E2E target: non-localhost host is not allowed.',
      );
    }

    if (uri.hasPort && (uri.port <= 0 || uri.port > 65535)) {
      throw StateError('Refusing local E2E target: invalid port number.');
    }

    if (uri.hasQuery || uri.hasFragment) {
      throw StateError(
        'Refusing local E2E target: query parameters and fragments are not allowed.',
      );
    }

    return uri;
  }
}

final class _LocalDbHarness {
  static const String _containerName = 'supabase_db_NOVA_BANK';

  static String _validateUuid(String id) {
    if (!_uuidPattern.hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'Expected a valid UUID');
    }
    return id;
  }

  static Future<void> _execSql(String sql) async {
    final result = await Process.run('docker', <String>[
      'exec',
      _containerName,
      'psql',
      '-U',
      'postgres',
      '-d',
      'postgres',
      '-v',
      'ON_ERROR_STOP=1',
      '-c',
      sql,
    ]);
    if (result.exitCode != 0) {
      throw StateError(
        'Local DB harness psql command failed (exit ${result.exitCode}): '
        '${result.stderr}',
      );
    }
  }

  /// Grants the `admin` role strictly to a single test-created user UUID.
  static Future<void> grantAdminRole(String userId) async {
    final safeId = _validateUuid(userId);
    await _execSql(
      "INSERT INTO public.user_roles (user_id, role) "
      "VALUES ('$safeId'::uuid, 'admin') "
      "ON CONFLICT (user_id, role) DO NOTHING;",
    );
  }

  /// Deletes ONLY the exact rows belonging to the test-created user UUIDs.
  /// Never resets the database or touches unrelated records.
  static Future<void> cleanupUsers(Iterable<String> userIds) async {
    final validated = userIds.map(_validateUuid).toSet().toList();
    if (validated.isEmpty) {
      return;
    }
    final inClause = validated.map((id) => "'$id'::uuid").join(', ');
    final sql =
        '''
BEGIN;
DELETE FROM public.idempotency_keys WHERE user_id IN ($inClause);
DELETE FROM public.transactions
  WHERE account_id IN (
    SELECT id FROM public.bank_accounts WHERE owner_user_id IN ($inClause)
  );
DELETE FROM public.transfers
  WHERE sender_account_id IN (
    SELECT id FROM public.bank_accounts WHERE owner_user_id IN ($inClause)
  ) OR recipient_account_id IN (
    SELECT id FROM public.bank_accounts WHERE owner_user_id IN ($inClause)
  );
DELETE FROM public.bank_accounts WHERE owner_user_id IN ($inClause);
DELETE FROM public.user_roles WHERE user_id IN ($inClause);
DELETE FROM public.profiles WHERE id IN ($inClause);
DELETE FROM auth.users WHERE id IN ($inClause);
COMMIT;
''';
    await _execSql(sql);
  }
}

final class _InMemoryGotrueAsyncStorage extends supabase.GotrueAsyncStorage {
  final Map<String, String> _store = <String, String>{};

  @override
  Future<String?> getItem({required String key}) async => _store[key];

  @override
  Future<void> removeItem({required String key}) async {
    _store.remove(key);
  }

  @override
  Future<void> setItem({required String key, required String value}) async {
    _store[key] = value;
  }
}

final class _UserClientBundle {
  final supabase.SupabaseClient client;
  final SupabaseAuthRepository authRepo;
  final SupabaseAccountRepository accountRepo;
  final SupabaseTransactionDataSource txDataSource;
  final SupabaseTransactionRepository txRepo;

  _UserClientBundle._({
    required this.client,
    required this.authRepo,
    required this.accountRepo,
    required this.txDataSource,
    required this.txRepo,
  });

  factory _UserClientBundle.create(_LocalSupabaseEnv env) {
    final client = supabase.SupabaseClient(
      env.url,
      env.publishableKey,
      authOptions: supabase.AuthClientOptions(
        autoRefreshToken: false,
        pkceAsyncStorage: _InMemoryGotrueAsyncStorage(),
      ),
    );
    final txDataSource = SupabaseTransactionDataSource(client: client);
    return _UserClientBundle._(
      client: client,
      authRepo: SupabaseAuthRepository(
        dataSource: SupabaseAuthDataSource(client: client),
      ),
      accountRepo: SupabaseAccountRepository(
        dataSource: SupabaseAccountDataSource(client: client),
      ),
      txDataSource: txDataSource,
      txRepo: SupabaseTransactionRepository(dataSource: txDataSource),
    );
  }

  Future<void> dispose() async {
    await client.dispose();
  }
}

void main() {
  group('Local Supabase E2E URL validation guard (AUD-M2)', () {
    test('accepts valid localhost and 127.0.0.1 HTTP/HTTPS URLs', () {
      for (final valid in <String>[
        'http://localhost:54321',
        'http://127.0.0.1:54321',
        'https://localhost:55321',
        'HTTP://LOCALHOST:55321',
        'http://127.0.0.1:55321/',
      ]) {
        final uri = _LocalSupabaseEnv.validateLocalUrl(valid);
        expect(uri.isAbsolute, isTrue);
      }
    });

    test(
      'rejects unsupported schemes, embedded credentials, queries, fragments, deceptive hosts, malformed URLs, and remote hosts without echoing sensitive input',
      () {
        const sensitiveInputs = <String>[
          'file://localhost/etc/passwd',
          'ftp://127.0.0.1:54321',
          'ws://localhost:54321',
          'http://adminuser:supersecretpass@127.0.0.1:54321',
          'http://localhost:54321?apikey=leak_query_token',
          'http://127.0.0.1:54321?',
          'http://127.0.0.1:54321#secret_fragment',
          'http://localhost.evil.com:54321',
          'http://127.0.0.1.evil.com:54321',
          'https://evil.example/localhost',
          'https://evil.example?host=127.0.0.1',
          'https://project-ref.supabase.co',
          'http://192.168.1.50:54321',
          '',
          'not-a-valid-url',
          'http://127.0.0.1:99999',
          'http://[::1',
        ];

        for (final rejected in sensitiveInputs) {
          expect(
            () => _LocalSupabaseEnv.validateLocalUrl(rejected),
            throwsA(
              isA<StateError>().having(
                (error) => error.message,
                'message',
                allOf(
                  isNot(contains('supersecretpass')),
                  isNot(contains('adminuser')),
                  isNot(contains('leak_query_token')),
                  isNot(contains('secret_fragment')),
                  isNot(contains('project-ref.supabase.co')),
                  isNot(contains('evil.com')),
                ),
              ),
            ),
          );
        }
      },
    );
  });

  group(
    'Local Supabase End-to-End Integration Suite',
    skip: !_runLocalE2e
        ? 'Opt-in local Supabase E2E suite. Run with '
              '--dart-define=NOVA_BANK_RUN_LOCAL_E2E=true'
        : false,
    () {
      late _LocalSupabaseEnv env;
      final activeBundles = <_UserClientBundle>[];
      late _UserClientBundle alice;
      late _UserClientBundle bob;
      late _UserClientBundle admin;

      final createdUserIds = <String>[];
      final runTag =
          '${DateTime.now().millisecondsSinceEpoch}-${_random.nextInt(99999)}';
      final aliceEmail = 'e2e-alice-$runTag@novabank.local';
      final bobEmail = 'e2e-bob-$runTag@novabank.local';
      final adminEmail = 'e2e-admin-$runTag@novabank.local';
      const testPassword = 'NovaBankE2e!Pass123';

      late User aliceUser;
      late User bobUser;
      late User adminUser;
      late BankAccount aliceAccount;
      late BankAccount bobAccount;

      setUpAll(() async {
        env = await _LocalSupabaseEnv.resolve();
        alice = _UserClientBundle.create(env);
        activeBundles.add(alice);
        bob = _UserClientBundle.create(env);
        activeBundles.add(bob);
        admin = _UserClientBundle.create(env);
        activeBundles.add(admin);
      });

      tearDownAll(() async {
        try {
          await _LocalDbHarness.cleanupUsers(createdUserIds);
        } finally {
          for (final bundle in activeBundles) {
            await bundle.dispose();
          }
        }
      });

      test(
        '1. Registration, login, and invalid credentials rejection',
        () async {
          final aliceReg = await alice.authRepo.register(
            email: aliceEmail,
            password: testPassword,
            username: 'AliceE2E',
          );
          expect(aliceReg, isA<Success<RegistrationResult>>());
          final aliceOutcome = (aliceReg as Success<RegistrationResult>).value;
          expect(aliceOutcome, isA<RegistrationAuthenticated>());
          aliceUser = (aliceOutcome as RegistrationAuthenticated).user;
          createdUserIds.add(aliceUser.id);
          expect(aliceUser.email, aliceEmail);

          final bobReg = await bob.authRepo.register(
            email: bobEmail,
            password: testPassword,
            username: 'BobE2E',
          );
          expect(bobReg, isA<Success<RegistrationResult>>());
          bobUser =
              ((bobReg as Success<RegistrationResult>).value
                      as RegistrationAuthenticated)
                  .user;
          createdUserIds.add(bobUser.id);

          final adminReg = await admin.authRepo.register(
            email: adminEmail,
            password: testPassword,
            username: 'AdminE2E',
          );
          expect(adminReg, isA<Success<RegistrationResult>>());
          adminUser =
              ((adminReg as Success<RegistrationResult>).value
                      as RegistrationAuthenticated)
                  .user;
          createdUserIds.add(adminUser.id);

          // Logout Alice, verify wrong password is rejected, then log back in.
          expect(await alice.authRepo.logout(), isA<Success<void>>());

          final badLogin = await alice.authRepo.login(
            email: aliceEmail,
            password: 'WrongPassword!999',
          );
          expect(badLogin, isA<Failure<User>>());
          expect(
            (badLogin as Failure<User>).failure,
            const UnauthenticatedFailure(code: 'invalid_credentials'),
          );

          final goodLogin = await alice.authRepo.login(
            email: aliceEmail,
            password: testPassword,
          );
          expect(goodLogin, isA<Success<User>>());
          expect((goodLogin as Success<User>).value.id, aliceUser.id);
        },
      );

      test(
        '2. Session restoration: active session, expired-but-refreshable session, and invalid refresh token',
        () async {
          // Valid active session restores immediately.
          final activeResult = await alice.authRepo.getCurrentUser();
          expect(activeResult, isA<Success<User?>>());
          expect((activeResult as Success<User?>).value?.id, aliceUser.id);

          // Simulate app restart with an expired access token + live refresh token.
          final liveSession = alice.client.auth.currentSession;
          expect(liveSession, isNotNull);
          expect(liveSession!.refreshToken, isNotNull);

          final expiredButRefreshable = _UserClientBundle.create(env);
          addTearDown(expiredButRefreshable.dispose);

          // GoTrue derives Session.expiresAt from the JWT access_token `exp` claim
          // with a 30s expiry margin (`Constants.expiryMargin`). Seed a token
          // expiring in 32s so recoverSession loads it without refreshing, then
          // wait 3s so it crosses inside the 30s margin (`isExpired == true`)
          // and getCurrentUser() exercises live GoTrue refresh.
          String jwtWithExp(int expSeconds) {
            final header = base64Url
                .encode(utf8.encode('{"alg":"HS256","typ":"JWT"}'))
                .replaceAll('=', '');
            final payload = base64Url
                .encode(
                  utf8.encode('{"sub":"${aliceUser.id}","exp":$expSeconds}'),
                )
                .replaceAll('=', '');
            return '$header.$payload.sig';
          }

          final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
          final soonExpiringJwt = jwtWithExp(nowSeconds + 32);
          final soonExpiringJson = jsonEncode(<String, dynamic>{
            'access_token': soonExpiringJwt,
            'token_type': liveSession.tokenType,
            'expires_in': 3600,
            'expires_at': nowSeconds + 32,
            'refresh_token': liveSession.refreshToken,
            'user': liveSession.user.toJson(),
          });
          await expiredButRefreshable.client.auth.recoverSession(
            soonExpiringJson,
          );

          final unrecoverable = _UserClientBundle.create(env);
          addTearDown(unrecoverable.dispose);

          final badSessionJson = jsonEncode(<String, dynamic>{
            'access_token': soonExpiringJwt,
            'token_type': liveSession.tokenType,
            'expires_in': 3600,
            'expires_at': nowSeconds + 32,
            'refresh_token': 'invalid-refresh-token-e2e-$runTag',
            'user': liveSession.user.toJson(),
          });
          await unrecoverable.client.auth.recoverSession(badSessionJson);

          await Future<void>.delayed(const Duration(seconds: 3));
          expect(
            expiredButRefreshable.client.auth.currentSession!.isExpired,
            isTrue,
          );
          expect(unrecoverable.client.auth.currentSession!.isExpired, isTrue);

          final restoredResult = await expiredButRefreshable.authRepo
              .getCurrentUser();
          expect(restoredResult, isA<Success<User?>>());
          expect((restoredResult as Success<User?>).value?.id, aliceUser.id);
          expect(
            expiredButRefreshable.client.auth.currentSession!.isExpired,
            isFalse,
          );

          // Re-login Alice's primary client since refresh token rotation rotated the token.
          final relogin = await alice.authRepo.login(
            email: aliceEmail,
            password: testPassword,
          );
          expect(relogin, isA<Success<User>>());

          // Unrecoverable expired session with invalid refresh token resolves to null.
          final unrecoverableResult = await unrecoverable.authRepo
              .getCurrentUser();
          expect(unrecoverableResult, isA<Success<User?>>());
          expect((unrecoverableResult as Success<User?>).value, isNull);
        },
      );

      test(
        '3. Primary account provisioning, reads, and cross-user RLS ownership isolation',
        () async {
          final beforeProvision = await alice.accountRepo.getCurrentAccount();
          expect(beforeProvision, isA<Success<BankAccount?>>());
          expect((beforeProvision as Success<BankAccount?>).value, isNull);

          final aliceProvisioned = await alice.accountRepo
              .provisionPrimaryAccount(currencyCode: 'USD');
          expect(aliceProvisioned, isA<Success<BankAccount>>());
          aliceAccount = (aliceProvisioned as Success<BankAccount>).value;
          expect(aliceAccount.ownerUserId, aliceUser.id);
          expect(aliceAccount.accountNumber, startsWith('NB-'));
          expect(aliceAccount.balance.minorUnits, 0);
          expect(aliceAccount.status, BankAccountStatus.active);

          // Idempotent second call returns the same primary account.
          final aliceProvisionedAgain = await alice.accountRepo
              .provisionPrimaryAccount(currencyCode: 'USD');
          expect(aliceProvisionedAgain, isA<Success<BankAccount>>());
          expect(
            (aliceProvisionedAgain as Success<BankAccount>).value.id,
            aliceAccount.id,
          );

          final bobProvisioned = await bob.accountRepo.provisionPrimaryAccount(
            currencyCode: 'USD',
          );
          expect(bobProvisioned, isA<Success<BankAccount>>());
          bobAccount = (bobProvisioned as Success<BankAccount>).value;
          expect(bobAccount.ownerUserId, bobUser.id);
          expect(bobAccount.id, isNot(aliceAccount.id));

          // RLS isolation: Alice cannot read Bob's account by ID or via getAccounts().
          final crossRead = await alice.accountRepo.getAccountById(
            accountId: bobAccount.id,
          );
          expect(crossRead, isA<Failure<BankAccount>>());
          expect(
            (crossRead as Failure<BankAccount>).failure,
            NotFoundFailure(resource: 'account', identifier: bobAccount.id),
          );

          final aliceAccounts = await alice.accountRepo.getAccounts();
          expect(aliceAccounts, isA<Success<List<BankAccount>>>());
          expect(
            (aliceAccounts as Success<List<BankAccount>>).value.map(
              (a) => a.id,
            ),
            equals(<String>[aliceAccount.id]),
          );
        },
      );

      test(
        '4. Admin capability and Admin deposit: non-admin denied, promoted admin succeeds with idempotency',
        () async {
          final aliceIsAdmin = await alice.accountRepo.isCurrentUserAdmin();
          expect(aliceIsAdmin, isA<Success<bool>>());
          expect((aliceIsAdmin as Success<bool>).value, isFalse);

          final unauthorizedDeposit = await alice.accountRepo.adminDeposit(
            targetAccountNumber: aliceAccount.accountNumber,
            amount: Money.fromMinorUnits(50000, currencyCode: 'USD'),
            idempotencyKey: _uuidV4(),
          );
          expect(unauthorizedDeposit, isA<Failure<AdminDepositReceipt>>());
          expect(
            (unauthorizedDeposit as Failure<AdminDepositReceipt>).failure,
            isA<UnauthorizedFailure>().having(
              (f) => f.action,
              'action',
              'admin_required',
            ),
          );

          // Grant admin role in local Postgres to our dedicated E2E admin user.
          await _LocalDbHarness.grantAdminRole(adminUser.id);

          final adminCheck = await admin.accountRepo.isCurrentUserAdmin();
          expect(adminCheck, isA<Success<bool>>());
          expect((adminCheck as Success<bool>).value, isTrue);

          final depositKey = _uuidV4();
          final depositResult = await admin.accountRepo.adminDeposit(
            targetAccountNumber: aliceAccount.accountNumber,
            amount: Money.fromMinorUnits(50000, currencyCode: 'USD'),
            idempotencyKey: depositKey,
            description: 'Initial E2E funding',
          );
          expect(depositResult, isA<Success<AdminDepositReceipt>>());
          final receipt = (depositResult as Success<AdminDepositReceipt>).value;
          expect(receipt.accountNumber, aliceAccount.accountNumber);
          expect(receipt.amount.minorUnits, 50000);
          expect(receipt.balance.minorUnits, 50000);
          expect(receipt.performedByUserId, adminUser.id);

          // Idempotent replay returns same transaction without double crediting.
          final replayResult = await admin.accountRepo.adminDeposit(
            targetAccountNumber: aliceAccount.accountNumber,
            amount: Money.fromMinorUnits(50000, currencyCode: 'USD'),
            idempotencyKey: depositKey,
            description: 'Initial E2E funding',
          );
          expect(replayResult, isA<Success<AdminDepositReceipt>>());
          final replayReceipt =
              (replayResult as Success<AdminDepositReceipt>).value;
          expect(replayReceipt.transactionId, receipt.transactionId);
          expect(replayReceipt.balance.minorUnits, 50000);

          // Altered payload with same key fails with idempotency_key_reused.
          final conflictResult = await admin.accountRepo.adminDeposit(
            targetAccountNumber: aliceAccount.accountNumber,
            amount: Money.fromMinorUnits(60000, currencyCode: 'USD'),
            idempotencyKey: depositKey,
          );
          expect(conflictResult, isA<Failure<AdminDepositReceipt>>());
          expect(
            (conflictResult as Failure<AdminDepositReceipt>).failure,
            isA<ConflictFailure>().having(
              (f) => f.code,
              'code',
              'idempotency_key_reused',
            ),
          );

          // AUD-L1: Re-read DB-backed account balance and transaction ledger
          // to verify exactly one deposit was persisted after replay & conflict.
          final aliceAccountAfterDeposit = await alice.accountRepo
              .getCurrentAccount();
          expect(aliceAccountAfterDeposit, isA<Success<BankAccount?>>());
          expect(
            (aliceAccountAfterDeposit as Success<BankAccount?>).value!.balance,
            Money.fromMinorUnits(50000, currencyCode: 'USD'),
          );

          final aliceTxsAfterDeposit = await alice.txRepo.getTransactions(
            accountId: aliceAccount.id,
          );
          expect(aliceTxsAfterDeposit, isA<Success<List<BankTransaction>>>());
          final depositLedger =
              (aliceTxsAfterDeposit as Success<List<BankTransaction>>).value;
          expect(depositLedger, hasLength(1));
          expect(depositLedger.single.id, receipt.transactionId);
          expect(depositLedger.single.type, BankTransactionType.deposit);
          expect(
            depositLedger.single.amount,
            Money.fromMinorUnits(50000, currencyCode: 'USD'),
          );
        },
      );

      test(
        '5. Customer withdraw: debits own account and rejects insufficient funds without mutating balance',
        () async {
          final withdrawResult = await alice.accountRepo.withdraw(
            amount: Money.fromMinorUnits(12000, currencyCode: 'USD'),
            idempotencyKey: _uuidV4(),
          );
          expect(withdrawResult, isA<Success<BankAccount>>());
          expect(
            (withdrawResult as Success<BankAccount>).value.balance.minorUnits,
            38000,
          );

          final overdraftResult = await alice.accountRepo.withdraw(
            amount: Money.fromMinorUnits(99900, currencyCode: 'USD'),
            idempotencyKey: _uuidV4(),
          );
          expect(overdraftResult, isA<Failure<BankAccount>>());
          final failure = (overdraftResult as Failure<BankAccount>).failure;
          expect(failure, isA<InsufficientFundsFailure>());
          final insufficient = failure as InsufficientFundsFailure;
          expect(insufficient.requiredAmount.minorUnits, 99900);
          expect(insufficient.availableAmount.minorUnits, 38000);

          // Balance must remain unchanged at 38000.
          final afterOverdraft = await alice.accountRepo.getCurrentAccount();
          expect(afterOverdraft, isA<Success<BankAccount?>>());
          expect(
            (afterOverdraft as Success<BankAccount?>).value!.balance.minorUnits,
            38000,
          );
        },
      );

      test(
        '6. Customer transfer: public account number, two-leg ledger, privacy boundary, self-transfer rejection, and idempotency',
        () async {
          final transferKey = _uuidV4();
          final transferResult = await alice.accountRepo.transfer(
            recipientAccountId: bobAccount.accountNumber,
            amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
            idempotencyKey: transferKey,
          );
          expect(transferResult, isA<Success<TransferReceipt>>());
          final receipt = (transferResult as Success<TransferReceipt>).value;
          expect(receipt.senderAccountId, aliceAccount.id);
          expect(receipt.recipientAccountId, isNull);
          expect(receipt.recipientAccountNumber, bobAccount.accountNumber);
          expect(receipt.amount.minorUnits, 15000);

          // Idempotent replay returns identical transferId & senderTransactionId.
          final replayResult = await alice.accountRepo.transfer(
            recipientAccountId: bobAccount.accountNumber,
            amount: Money.fromMinorUnits(15000, currencyCode: 'USD'),
            idempotencyKey: transferKey,
          );
          expect(replayResult, isA<Success<TransferReceipt>>());
          final replay = (replayResult as Success<TransferReceipt>).value;
          expect(replay.transferId, receipt.transferId);
          expect(replay.senderTransactionId, receipt.senderTransactionId);

          // Altered payload with same key fails with idempotency_key_reused.
          final conflictResult = await alice.accountRepo.transfer(
            recipientAccountId: bobAccount.accountNumber,
            amount: Money.fromMinorUnits(16000, currencyCode: 'USD'),
            idempotencyKey: transferKey,
          );
          expect(conflictResult, isA<Failure<TransferReceipt>>());
          expect(
            (conflictResult as Failure<TransferReceipt>).failure,
            isA<ConflictFailure>().having(
              (f) => f.code,
              'code',
              'idempotency_key_reused',
            ),
          );

          // Self-transfer rejected.
          final selfTransfer = await alice.accountRepo.transfer(
            recipientAccountId: aliceAccount.accountNumber,
            amount: Money.fromMinorUnits(1000, currencyCode: 'USD'),
            idempotencyKey: _uuidV4(),
          );
          expect(selfTransfer, isA<Failure<TransferReceipt>>());
          expect(
            (selfTransfer as Failure<TransferReceipt>).failure,
            const ConflictFailure(resource: 'transfer', code: 'self_transfer'),
          );

          // Verify both balances and paired DB-backed two-leg ledger entries
          // sharing the exact same transfer_id without duplicate legs (AUD-L2).
          final aliceAfter = await alice.accountRepo.getCurrentAccount();
          final bobAfter = await bob.accountRepo.getCurrentAccount();
          expect(
            (aliceAfter as Success<BankAccount?>).value!.balance,
            Money.fromMinorUnits(23000, currencyCode: 'USD'),
          );
          expect(
            (bobAfter as Success<BankAccount?>).value!.balance,
            Money.fromMinorUnits(15000, currencyCode: 'USD'),
          );

          final aliceRawPage = await alice.txDataSource.getTransactionsPage(
            accountId: aliceAccount.id,
            limit: 10,
          );
          final aliceTransferLegs = aliceRawPage.records
              .where((r) => r.type == BankTransactionType.transferDebit)
              .toList();
          expect(aliceTransferLegs, hasLength(1));
          final senderLeg = aliceTransferLegs.single;
          expect(senderLeg.id, receipt.senderTransactionId);
          expect(senderLeg.type, BankTransactionType.transferDebit);
          expect(senderLeg.amountMinorUnits, 15000);
          expect(senderLeg.transferId, receipt.transferId);

          final bobRawPage = await bob.txDataSource.getTransactionsPage(
            accountId: bobAccount.id,
            limit: 10,
          );
          expect(bobRawPage.records, hasLength(1));
          final recipientLeg = bobRawPage.records.single;
          expect(recipientLeg.id, receipt.recipientTransactionId);
          expect(recipientLeg.type, BankTransactionType.transferCredit);
          expect(recipientLeg.amountMinorUnits, 15000);
          expect(recipientLeg.transferId, receipt.transferId);
          expect(senderLeg.transferId, equals(recipientLeg.transferId));
        },
      );

      test(
        '7. Transaction history: real PostgREST keyset pagination and cross-user RLS isolation',
        () async {
          // Add 3 small withdrawals so Alice has 6 total ledger entries.
          for (final cents in <int>[100, 200, 300]) {
            final res = await alice.accountRepo.withdraw(
              amount: Money.fromMinorUnits(cents, currencyCode: 'USD'),
              idempotencyKey: _uuidV4(),
            );
            expect(res, isA<Success<BankAccount>>());
          }

          final collected = <BankTransaction>[];
          TransactionCursor? cursor;
          var pages = 0;

          while (true) {
            final pageResult = await alice.txRepo.getTransactionsPage(
              accountId: aliceAccount.id,
              limit: 2,
              cursor: cursor,
            );
            expect(pageResult, isA<Success<TransactionPage>>());
            final page = (pageResult as Success<TransactionPage>).value;
            pages += 1;
            collected.addAll(page.items);
            if (!page.hasMore) {
              expect(page.nextCursor, isNull);
              break;
            }
            expect(page.nextCursor, isNotNull);
            cursor = page.nextCursor;
            expect(pages, lessThan(10));
          }

          expect(pages, greaterThanOrEqualTo(3));
          expect(collected, hasLength(6));
          expect(collected.map((t) => t.id).toSet(), hasLength(6));

          // Verify deterministic created_at DESC, id DESC ordering.
          for (var i = 1; i < collected.length; i++) {
            final prev = collected[i - 1];
            final curr = collected[i];
            final timeOrder = prev.createdAt.compareTo(curr.createdAt);
            expect(timeOrder, greaterThanOrEqualTo(0));
            if (timeOrder == 0) {
              expect(prev.id.compareTo(curr.id), greaterThan(0));
            }
          }

          // Cross-user RLS isolation: Bob cannot read Alice's transaction history.
          final crossTx = await bob.txRepo.getTransactionsPage(
            accountId: aliceAccount.id,
            limit: 10,
          );
          expect(crossTx, isA<Success<TransactionPage>>());
          expect((crossTx as Success<TransactionPage>).value.items, isEmpty);
        },
      );

      test(
        '8. Logout clears session, rejects subsequent unauthenticated requests, and allows clean user switch without data leakage',
        () async {
          final shared = _UserClientBundle.create(env);
          addTearDown(shared.dispose);

          final loginAlice = await shared.authRepo.login(
            email: aliceEmail,
            password: testPassword,
          );
          expect(loginAlice, isA<Success<User>>());

          final aliceAcc = await shared.accountRepo.getCurrentAccount();
          expect(
            (aliceAcc as Success<BankAccount?>).value?.accountNumber,
            aliceAccount.accountNumber,
          );

          // Logout and verify unauthenticated state.
          expect(await shared.authRepo.logout(), isA<Success<void>>());
          final currentAfterLogout = await shared.authRepo.getCurrentUser();
          expect(currentAfterLogout, isA<Success<User?>>());
          expect((currentAfterLogout as Success<User?>).value, isNull);

          final unauthAccountRead = await shared.accountRepo
              .getCurrentAccount();
          expect(unauthAccountRead, isA<Failure<BankAccount?>>());
          expect(
            (unauthAccountRead as Failure<BankAccount?>).failure,
            const UnauthenticatedFailure(code: 'session_expired'),
          );

          // Sign in as Bob on the same client: zero Alice data leakage.
          final loginBob = await shared.authRepo.login(
            email: bobEmail,
            password: testPassword,
          );
          expect(loginBob, isA<Success<User>>());

          final bobAcc = await shared.accountRepo.getCurrentAccount();
          expect(
            (bobAcc as Success<BankAccount?>).value?.accountNumber,
            bobAccount.accountNumber,
          );
          final bobTxs = await shared.txRepo.getTransactions(
            accountId: bobAccount.id,
          );
          expect(
            (bobTxs as Success<List<BankTransaction>>).value,
            hasLength(1),
          );
        },
      );
    },
  );
}
