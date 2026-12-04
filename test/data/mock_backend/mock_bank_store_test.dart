import 'dart:async';
import 'dart:io';

import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_config.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late Box<Map> box;
  late MockBankConfig config;
  late MockBankStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('nova_bank_store_test_');
    Hive.init(tempDir.path);
    box = await Hive.openBox<Map>('mock_bank_state');
    config = MockBankConfig(
      currencyCode: 'usd',
      initialUserBalance: Money.fromMinorUnits(500000, currencyCode: 'USD'),
      demoRecipientAccountId: 'NB-100001',
      demoRecipientInitialBalance: Money.fromMinorUnits(
        100000,
        currencyCode: 'USD',
      ),
    );
    store = MockBankStore(box: box, config: config);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('MockBankConfig', () {
    test('normalizes currencyCode and preserves Money amounts', () {
      expect(config.currencyCode, 'USD');
      expect(
        config.initialUserBalance,
        Money.fromMinorUnits(500000, currencyCode: 'USD'),
      );
      expect(config.demoRecipientAccountId, 'NB-100001');
      expect(
        config.demoRecipientInitialBalance,
        Money.fromMinorUnits(100000, currencyCode: 'USD'),
      );
    });

    test(
      'defaults demo recipient balance to zero when omitted and validates mismatches',
      () {
        final defaultDemo = MockBankConfig(
          currencyCode: 'eur',
          initialUserBalance: Money.fromMinorUnits(10000, currencyCode: 'EUR'),
          demoRecipientAccountId: 'NB-100002',
        );
        expect(defaultDemo.currencyCode, 'EUR');
        expect(
          defaultDemo.demoRecipientInitialBalance,
          Money.zero(currencyCode: 'EUR'),
        );

        expect(
          () => MockBankConfig(
            currencyCode: 'USD',
            initialUserBalance: Money.fromMinorUnits(100, currencyCode: 'EUR'),
            demoRecipientAccountId: 'NB-100001',
          ),
          throwsArgumentError,
        );
        expect(
          () => MockBankConfig(
            currencyCode: 'USD',
            initialUserBalance: Money.fromMinorUnits(-1, currencyCode: 'USD'),
            demoRecipientAccountId: 'NB-100001',
          ),
          throwsArgumentError,
        );
        expect(
          () => MockBankConfig(
            currencyCode: 'USD',
            initialUserBalance: Money.zero(currencyCode: 'USD'),
            demoRecipientAccountId: '   ',
          ),
          throwsArgumentError,
        );
      },
    );

    test(
      'supports KWD 3-decimal config and unregistered currencies with matching precision',
      () {
        final kwdConfig = MockBankConfig(
          currencyCode: 'kwd',
          initialUserBalance: Money.tryParseMajorUnits(
            '5000.000',
            currencyCode: 'KWD',
          )!,
          demoRecipientAccountId: 'NB-100001',
        );
        expect(kwdConfig.currencyCode, 'KWD');
        expect(kwdConfig.fractionalDigits, 3);
        expect(
          kwdConfig.demoRecipientInitialBalance,
          Money.zero(currencyCode: 'KWD'),
        );
        expect(kwdConfig.demoRecipientInitialBalance.toString(), 'KWD 0.000');

        final customConfig = MockBankConfig(
          currencyCode: 'XYZ',
          initialUserBalance: Money.fromMinorUnits(
            1000,
            currencyCode: 'XYZ',
            fractionalDigits: 3,
          ),
          demoRecipientAccountId: 'NB-100001',
        );
        expect(customConfig.fractionalDigits, 3);
        expect(
          customConfig.demoRecipientInitialBalance,
          Money.zero(currencyCode: 'XYZ', fractionalDigits: 3),
        );

        expect(
          () => MockBankConfig(
            currencyCode: 'XYZ',
            initialUserBalance: Money.fromMinorUnits(
              1000,
              currencyCode: 'XYZ',
              fractionalDigits: 3,
            ),
            demoRecipientAccountId: 'NB-100001',
            demoRecipientInitialBalance: Money.fromMinorUnits(
              100,
              currencyCode: 'XYZ',
              fractionalDigits: 2,
            ),
          ),
          throwsArgumentError,
        );
      },
    );
  });

  group('MockBankStore', () {
    test(
      'creates initial state under state key and seeds demo recipient account only',
      () async {
        expect(box.containsKey(MockBankStore.stateKey), isFalse);

        await store.initialize();

        expect(box.containsKey(MockBankStore.stateKey), isTrue);
        final state = await store.readState();

        expect(state['schemaVersion'], MockBankStore.currentSchemaVersion);
        expect(state['activeSessionUserId'], isNull);
        expect(state['users'], isEmpty);

        final accounts = state['accounts'] as Map<String, dynamic>;
        expect(accounts.keys, equals(['NB-100001']));
        final demo = accounts['NB-100001'] as Map<String, dynamic>;
        expect(demo['id'], 'NB-100001');
        expect(demo['ownerUserId'], MockBankConfig.demoRecipientOwnerId);
        expect(demo['balanceMinorUnits'], 100000);
        expect(demo['currencyCode'], 'USD');

        final txByAccount =
            state['transactionsByAccount'] as Map<String, dynamic>;
        expect(txByAccount['NB-100001'], isEmpty);
        expect(state['transferReceipts'], isEmpty);
      },
    );

    test(
      'reading or updating an uninitialized empty store throws without persisting data',
      () async {
        expect(box.containsKey(MockBankStore.stateKey), isFalse);

        await expectLater(
          store.readState(),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'not_initialized',
            ),
          ),
        );
        expect(box.containsKey(MockBankStore.stateKey), isFalse);

        await expectLater(
          store.update<void>((state) => (nextState: state, result: null)),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'not_initialized',
            ),
          ),
        );
        expect(box.containsKey(MockBankStore.stateKey), isFalse);
      },
    );

    test(
      'initialize is idempotent and preserves existing users and balances',
      () async {
        await store.initialize();

        await store.update<void>((workingCopy) {
          final users = workingCopy['users'] as Map<String, dynamic>;
          users['usr-1'] = <String, dynamic>{
            'id': 'usr-1',
            'username': 'alice',
            'normalizedUsername': 'alice',
            'passwordHash': 'hash-1',
          };
          final accounts = workingCopy['accounts'] as Map<String, dynamic>;
          accounts['NB-200001'] = <String, dynamic>{
            'id': 'NB-200001',
            'ownerUserId': 'usr-1',
            'balanceMinorUnits': 425000,
            'currencyCode': 'USD',
          };
          final demo = accounts['NB-100001'] as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 175000;
          workingCopy['activeSessionUserId'] = 'usr-1';
          return (nextState: workingCopy, result: null);
        });

        await store.initialize();
        await store.initialize();

        final state = await store.readState();
        final users = state['users'] as Map<String, dynamic>;
        final accounts = state['accounts'] as Map<String, dynamic>;

        expect(state['activeSessionUserId'], 'usr-1');
        expect(users.containsKey('usr-1'), isTrue);
        expect((accounts['NB-200001'] as Map)['balanceMinorUnits'], 425000);
        expect((accounts['NB-100001'] as Map)['balanceMinorUnits'], 175000);
      },
    );

    test(
      'returns safe deep copies that isolate persisted state from caller mutations',
      () async {
        await store.initialize();

        final firstRead = await store.readState();
        (firstRead['users'] as Map<String, dynamic>)['injected'] =
            <String, dynamic>{'id': 'injected'};
        final accounts = firstRead['accounts'] as Map<String, dynamic>;
        (accounts['NB-100001'] as Map<String, dynamic>)['balanceMinorUnits'] =
            9999999;
        ((firstRead['transactionsByAccount']
                    as Map<String, dynamic>)['NB-100001']
                as List<dynamic>)
            .add(<String, dynamic>{'id': 'tampered'});

        final secondRead = await store.readState();
        expect(secondRead['users'], isEmpty);
        expect(
          ((secondRead['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          100000,
        );
        expect(
          (secondRead['transactionsByAccount'] as Map)['NB-100001'],
          isEmpty,
        );
      },
    );

    test(
      'serializes concurrent writes and makes readers wait for pending writes',
      () async {
        await store.initialize();

        final firstWriteStarted = Completer<void>();
        final allowFirstWriteToFinish = Completer<void>();
        final events = <String>[];

        final write1 = store.update<void>((state) async {
          events.add('write1:start');
          firstWriteStarted.complete();
          await allowFirstWriteToFinish.future;
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = (demo['balanceMinorUnits'] as int) + 5000;
          events.add('write1:end');
          return (nextState: state, result: null);
        });

        await firstWriteStarted.future;

        final write2 = store.update<void>((state) {
          events.add('write2');
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = (demo['balanceMinorUnits'] as int) + 2500;
          return (nextState: state, result: null);
        });

        final readerAfterWrites = store.readState().then((state) {
          events.add('read');
          return ((state['accounts'] as Map)['NB-100001']
                  as Map)['balanceMinorUnits']
              as int;
        });

        allowFirstWriteToFinish.complete();
        await Future.wait<void>([write1, write2]);
        final observedBalance = await readerAfterWrites;

        expect(
          events,
          equals(['write1:start', 'write1:end', 'write2', 'read']),
        );
        expect(observedBalance, 107500);
      },
    );

    test(
      'rejects nested read, update, and initialize calls immediately without deadlocking the queue',
      () async {
        await store.initialize();

        await expectLater(
          store.update<void>((state) async {
            await store.readState();
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        await expectLater(
          store.update<void>((state) async {
            await store.update<void>(
              (inner) => (nextState: inner, result: null),
            );
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        await expectLater(
          store.update<void>((state) async {
            await store.initialize();
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        // Outer queue must remain usable after failed nested operations.
        await store.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 123400;
          return (nextState: state, result: null);
        });

        final afterNestedFailures = await store.readState();
        expect(
          ((afterNestedFailures['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          123400,
        );
      },
    );

    test(
      'rejects missing required state maps and unsupported schema versions without erasing persisted data',
      () async {
        await box.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': 99,
          'activeSessionUserId': null,
          'users': <String, dynamic>{},
          'accounts': <String, dynamic>{},
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });

        await expectLater(
          store.readState(),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'unsupported_schema_version',
            ),
          ),
        );
        await expectLater(
          store.initialize(),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'unsupported_schema_version',
            ),
          ),
        );
        expect(box.get(MockBankStore.stateKey)?['schemaVersion'], 99);

        await box.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': MockBankStore.currentSchemaVersion,
          'activeSessionUserId': null,
          'users': <String, dynamic>{
            'usr-preserve': <String, dynamic>{'id': 'usr-preserve'},
          },
          // Missing 'accounts'
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });

        await expectLater(
          store.readState(),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'missing_or_invalid_accounts',
            ),
          ),
        );
        // Corrupted record must remain untouched, not silently reset.
        expect(
          (box.get(MockBankStore.stateKey)?['users'] as Map).containsKey(
            'usr-preserve',
          ),
          isTrue,
        );
      },
    );

    test(
      'persists state across closing and reopening a temporary Hive box',
      () async {
        await store.initialize();
        await store.update<void>((state) {
          final users = state['users'] as Map<String, dynamic>;
          users['usr-1'] = <String, dynamic>{
            'id': 'usr-1',
            'username': 'alice',
            'normalizedUsername': 'alice',
            'passwordHash': 'hash-alice',
          };
          final accounts = state['accounts'] as Map<String, dynamic>;
          accounts['NB-200001'] = <String, dynamic>{
            'id': 'NB-200001',
            'ownerUserId': 'usr-1',
            'balanceMinorUnits': 510000,
            'currencyCode': 'USD',
          };
          final txMap = state['transactionsByAccount'] as Map<String, dynamic>;
          txMap['NB-200001'] = <dynamic>[
            <String, dynamic>{
              'id': 'tx-1',
              'accountId': 'NB-200001',
              'type': 'deposit',
              'amountMinorUnits': 10000,
              'currencyCode': 'USD',
              'createdAtIso': '2026-11-19T12:00:00.000Z',
              'description': 'Deposit',
            },
          ];
          state['activeSessionUserId'] = 'usr-1';
          return (nextState: state, result: null);
        });

        await box.close();

        final reopenedBox = await Hive.openBox<Map>('mock_bank_state');
        final reopenedStore = MockBankStore(box: reopenedBox, config: config);
        await reopenedStore.initialize();
        final reloaded = await reopenedStore.readState();

        expect(reloaded['activeSessionUserId'], 'usr-1');
        expect(
          ((reloaded['users'] as Map<String, dynamic>)['usr-1']
              as Map<String, dynamic>)['username'],
          'alice',
        );
        expect(
          ((reloaded['accounts'] as Map<String, dynamic>)['NB-200001']
              as Map<String, dynamic>)['balanceMinorUnits'],
          510000,
        );
        expect(
          ((reloaded['transactionsByAccount']
                  as Map<String, dynamic>)['NB-200001']
              as List<dynamic>),
          hasLength(1),
        );
      },
    );

    test(
      'failed state mutation leaves previously persisted state unchanged and keeps queue healthy',
      () async {
        await store.initialize();

        await expectLater(
          store.update<void>((workingCopy) {
            final demo =
                (workingCopy['accounts'] as Map<String, dynamic>)['NB-100001']
                    as Map<String, dynamic>;
            demo['balanceMinorUnits'] = 0;
            workingCopy['activeSessionUserId'] = 'corrupted';
            throw StateError('Simulated mutation failure before persist');
          }),
          throwsStateError,
        );

        final afterFailure = await store.readState();
        expect(afterFailure['activeSessionUserId'], isNull);
        expect(
          ((afterFailure['accounts'] as Map<String, dynamic>)['NB-100001']
              as Map<String, dynamic>)['balanceMinorUnits'],
          100000,
        );

        // Verify subsequent mutations still succeed after a failed queued op.
        await store.update<void>((workingCopy) {
          final demo =
              (workingCopy['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 105000;
          return (nextState: workingCopy, result: null);
        });

        final recovered = await store.readState();
        expect(
          ((recovered['accounts'] as Map<String, dynamic>)['NB-100001']
              as Map<String, dynamic>)['balanceMinorUnits'],
          105000,
        );
      },
    );
  });

  group('MockBankStore Phase 3.2 re-entrancy hardening', () {
    test(
      'rejects nested readState, update, and initialize after await inside update without deadlocking queue',
      () async {
        await store.initialize();

        await expectLater(
          store.update<void>((state) async {
            await Future<void>.delayed(Duration.zero);
            await store.readState();
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        await expectLater(
          store.update<void>((state) async {
            await Future<void>.delayed(Duration.zero);
            await store.update<void>(
              (inner) => (nextState: inner, result: null),
            );
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        await expectLater(
          store.update<void>((state) async {
            await Future<void>.delayed(Duration.zero);
            await store.initialize();
            return (nextState: state, result: null);
          }),
          throwsStateError,
        );

        await store.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 155000;
          return (nextState: state, result: null);
        });

        final recovered = await store.readState();
        expect(
          ((recovered['accounts'] as Map<String, dynamic>)['NB-100001']
              as Map<String, dynamic>)['balanceMinorUnits'],
          155000,
        );
      },
    );

    test(
      'delivers re-entrancy StateError asynchronously via Future without synchronous throw',
      () async {
        await store.initialize();

        Object? synchronousError;
        Object? capturedReadError;
        Object? capturedUpdateError;
        Object? capturedInitError;

        await store.update<void>((state) async {
          Future<void> nestedRead;
          Future<void> nestedUpdate;
          Future<void> nestedInit;

          try {
            nestedRead = store.readState().then<void>((_) {}).catchError((
              Object error,
            ) {
              capturedReadError = error;
            });
            nestedUpdate = store
                .update<void>((inner) => (nextState: inner, result: null))
                .catchError((Object error) {
                  capturedUpdateError = error;
                });
            nestedInit = store.initialize().catchError((Object error) {
              capturedInitError = error;
            });
          } catch (error) {
            synchronousError = error;
            rethrow;
          }

          await Future.wait<void>([nestedRead, nestedUpdate, nestedInit]);
          return (nextState: null, result: null);
        });

        expect(synchronousError, isNull);
        expect(capturedReadError, isA<StateError>());
        expect(capturedUpdateError, isA<StateError>());
        expect(capturedInitError, isA<StateError>());

        await store.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 111000;
          return (nextState: state, result: null);
        });
        expect(
          (((await store.readState())['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          111000,
        );
      },
    );

    test(
      'allows deferred callback captured in operation zone to access store after outer operation completes or fails',
      () async {
        await store.initialize();

        final successTrigger = Completer<void>();
        late final Future<int> deferredReadAfterSuccess;

        await store.update<void>((state) {
          deferredReadAfterSuccess = successTrigger.future.then((_) async {
            final latest = await store.readState();
            return ((latest['accounts'] as Map)['NB-100001']
                    as Map)['balanceMinorUnits']
                as int;
          });
          return (nextState: state, result: null);
        });

        successTrigger.complete();
        expect(await deferredReadAfterSuccess, 100000);

        final failureTrigger = Completer<void>();
        late final Future<void> deferredWriteAfterFailure;

        await expectLater(
          store.update<void>((state) {
            deferredWriteAfterFailure = failureTrigger.future.then((_) async {
              await store.update<void>((workingCopy) {
                final demo =
                    (workingCopy['accounts']
                            as Map<String, dynamic>)['NB-100001']
                        as Map<String, dynamic>;
                demo['balanceMinorUnits'] = 125000;
                return (nextState: workingCopy, result: null);
              });
            });
            throw StateError('Simulated outer failure');
          }),
          throwsStateError,
        );

        failureTrigger.complete();
        await deferredWriteAfterFailure;

        final updated = await store.readState();
        expect(
          ((updated['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          125000,
        );
      },
    );

    test(
      'independent MockBankStore instances over separate Hive boxes do not interfere',
      () async {
        final otherBox = await Hive.openBox<Map>('mock_bank_state_other');
        final otherStore = MockBankStore(box: otherBox, config: config);

        await store.initialize();
        await otherStore.initialize();

        await store.update<void>((state) async {
          final otherState = await otherStore.readState();
          expect(otherState['accounts'], contains('NB-100001'));

          await otherStore.update<void>((otherWorkingCopy) {
            final demo =
                (otherWorkingCopy['accounts']
                        as Map<String, dynamic>)['NB-100001']
                    as Map<String, dynamic>;
            demo['balanceMinorUnits'] = 222000;
            return (nextState: otherWorkingCopy, result: null);
          });

          return (nextState: state, result: null);
        });

        final mainAfter = await store.readState();
        final otherAfter = await otherStore.readState();
        expect(
          ((mainAfter['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          100000,
        );
        expect(
          ((otherAfter['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          222000,
        );
      },
    );
  });

  group('MockBankStore Phase 3.2 persisted record validation', () {
    Map<String, dynamic> validSchemaV1State() {
      return <String, dynamic>{
        'schemaVersion': MockBankStore.currentSchemaVersion,
        'activeSessionUserId': 'usr-1',
        'users': <String, dynamic>{
          'usr-1': <String, dynamic>{
            'id': 'usr-1',
            'username': 'Alice',
            'normalizedUsername': 'alice',
            'passwordHash': 'sha256-hash-1',
          },
        },
        'accounts': <String, dynamic>{
          'NB-100001': <String, dynamic>{
            'id': 'NB-100001',
            'ownerUserId': MockBankConfig.demoRecipientOwnerId,
            'balanceMinorUnits': 100000,
            'currencyCode': 'USD',
          },
          'NB-200001': <String, dynamic>{
            'id': 'NB-200001',
            'ownerUserId': 'usr-1',
            'balanceMinorUnits': 500000,
            'currencyCode': 'USD',
          },
        },
        'transactionsByAccount': <String, dynamic>{
          'NB-100001': <dynamic>[
            <String, dynamic>{
              'id': 'tx-2',
              'accountId': 'NB-100001',
              'type': 'transferCredit',
              'amountMinorUnits': 10000,
              'currencyCode': 'USD',
              'createdAtIso': '2026-11-19T12:05:00.000Z',
              'description': 'Transfer from NB-200001',
            },
          ],
          'NB-200001': <dynamic>[
            <String, dynamic>{
              'id': 'tx-1',
              'accountId': 'NB-200001',
              'type': 'transferDebit',
              'amountMinorUnits': 10000,
              'currencyCode': 'USD',
              'createdAtIso': '2026-11-19T12:05:00.000Z',
              'description': 'Transfer to NB-100001',
            },
          ],
        },
        'transferReceipts': <String, dynamic>{
          'trf-1': <String, dynamic>{
            'transferId': 'trf-1',
            'senderAccountId': 'NB-200001',
            'recipientAccountId': 'NB-100001',
            'senderTransactionId': 'tx-1',
            'recipientTransactionId': 'tx-2',
            'amountMinorUnits': 10000,
            'currencyCode': 'USD',
            'createdAtIso': '2026-11-19T12:05:00.000Z',
          },
        },
      };
    }

    Future<void> expectCorruptedStateRejected(
      Map<dynamic, dynamic> corruptedState, {
      required String expectedCode,
    }) async {
      await box.put(MockBankStore.stateKey, corruptedState);

      await expectLater(
        store.readState(),
        throwsA(
          isA<MockBankStorageException>().having(
            (e) => e.code,
            'code',
            expectedCode,
          ),
        ),
      );
      await expectLater(
        store.initialize(),
        throwsA(
          isA<MockBankStorageException>().having(
            (e) => e.code,
            'code',
            expectedCode,
          ),
        ),
      );
      await expectLater(
        store.update<void>((state) => (nextState: state, result: null)),
        throwsA(
          isA<MockBankStorageException>().having(
            (e) => e.code,
            'code',
            expectedCode,
          ),
        ),
      );

      // Corrupted persisted record must never be silently erased or reset.
      expect(box.containsKey(MockBankStore.stateKey), isTrue);
      expect(box.get(MockBankStore.stateKey), equals(corruptedState));
    }

    test('valid schema-v1 state remains readable without errors', () async {
      await box.put(MockBankStore.stateKey, validSchemaV1State());

      await store.initialize();
      final state = await store.readState();

      expect(state['activeSessionUserId'], 'usr-1');
      expect((state['users'] as Map).keys, contains('usr-1'));
      expect(
        (state['accounts'] as Map).keys,
        containsAll(['NB-100001', 'NB-200001']),
      );
      expect(
        (state['transactionsByAccount'] as Map)['NB-200001'],
        hasLength(1),
      );
      expect((state['transferReceipts'] as Map).keys, contains('trf-1'));
    });

    test(
      'rejects invalid user record fields without altering persisted data',
      () async {
        final missingUsername = validSchemaV1State();
        ((missingUsername['users'] as Map)['usr-1'] as Map)['username'] = '   ';
        await expectCorruptedStateRejected(
          missingUsername,
          expectedCode: 'invalid_user_record',
        );

        final mismatchedUserId = validSchemaV1State();
        ((mismatchedUserId['users'] as Map)['usr-1'] as Map)['id'] =
            'usr-other';
        await expectCorruptedStateRejected(
          mismatchedUserId,
          expectedCode: 'invalid_user_record',
        );

        final nonStringPasswordHash = validSchemaV1State();
        ((nonStringPasswordHash['users'] as Map)['usr-1']
                as Map)['passwordHash'] =
            12345;
        await expectCorruptedStateRejected(
          nonStringPasswordHash,
          expectedCode: 'invalid_user_record',
        );

        final missingNormalizedUsername = validSchemaV1State();
        ((missingNormalizedUsername['users'] as Map)['usr-1'] as Map).remove(
          'normalizedUsername',
        );
        await expectCorruptedStateRejected(
          missingNormalizedUsername,
          expectedCode: 'invalid_user_record',
        );
      },
    );

    test(
      'rejects invalid account balance and currency fields without altering persisted data',
      () async {
        final stringBalance = validSchemaV1State();
        ((stringBalance['accounts'] as Map)['NB-200001']
                as Map)['balanceMinorUnits'] =
            '500000';
        await expectCorruptedStateRejected(
          stringBalance,
          expectedCode: 'invalid_account_balance',
        );

        final doubleBalance = validSchemaV1State();
        ((doubleBalance['accounts'] as Map)['NB-200001']
                as Map)['balanceMinorUnits'] =
            5000.25;
        await expectCorruptedStateRejected(
          doubleBalance,
          expectedCode: 'invalid_account_balance',
        );

        final outOfSafeBoundsBalance = validSchemaV1State();
        ((outOfSafeBoundsBalance['accounts'] as Map)['NB-200001']
                as Map)['balanceMinorUnits'] =
            Money.maxSafeMinorUnits + 1;
        await expectCorruptedStateRejected(
          outOfSafeBoundsBalance,
          expectedCode: 'invalid_account_balance',
        );

        final nonStringCurrency = validSchemaV1State();
        ((nonStringCurrency['accounts'] as Map)['NB-200001']
                as Map)['currencyCode'] =
            840;
        await expectCorruptedStateRejected(
          nonStringCurrency,
          expectedCode: 'invalid_account_currency',
        );

        final invalidCurrencyFormat = validSchemaV1State();
        ((invalidCurrencyFormat['accounts'] as Map)['NB-200001']
                as Map)['currencyCode'] =
            'usd';
        await expectCorruptedStateRejected(
          invalidCurrencyFormat,
          expectedCode: 'invalid_account_currency',
        );
      },
    );

    test(
      'rejects invalid transaction fields (type, timestamp, missing id) without altering persisted data',
      () async {
        final invalidTxType = validSchemaV1State();
        (((invalidTxType['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['type'] =
            'wireTransfer';
        await expectCorruptedStateRejected(
          invalidTxType,
          expectedCode: 'invalid_transaction_type',
        );

        final invalidTimestamp = validSchemaV1State();
        (((invalidTimestamp['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['createdAtIso'] =
            'not-a-timestamp';
        await expectCorruptedStateRejected(
          invalidTimestamp,
          expectedCode: 'invalid_transaction_timestamp',
        );

        final missingTxId = validSchemaV1State();
        (((missingTxId['transactionsByAccount'] as Map)['NB-200001'] as List)[0]
                as Map)['id'] =
            '  ';
        await expectCorruptedStateRejected(
          missingTxId,
          expectedCode: 'invalid_transaction_id',
        );

        final nonPositiveTxAmount = validSchemaV1State();
        (((nonPositiveTxAmount['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['amountMinorUnits'] =
            0;
        await expectCorruptedStateRejected(
          nonPositiveTxAmount,
          expectedCode: 'invalid_transaction_amount',
        );

        final mismatchedTxAccountId = validSchemaV1State();
        (((mismatchedTxAccountId['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['accountId'] =
            'NB-100001';
        await expectCorruptedStateRejected(
          mismatchedTxAccountId,
          expectedCode: 'invalid_transaction_account_id',
        );
      },
    );

    test(
      'rejects invalid transfer receipt fields without altering persisted data',
      () async {
        final missingSenderTxId = validSchemaV1State();
        ((missingSenderTxId['transferReceipts'] as Map)['trf-1'] as Map).remove(
          'senderTransactionId',
        );
        await expectCorruptedStateRejected(
          missingSenderTxId,
          expectedCode: 'invalid_transfer_receipt',
        );

        final selfTransferReceipt = validSchemaV1State();
        ((selfTransferReceipt['transferReceipts'] as Map)['trf-1']
                as Map)['recipientAccountId'] =
            'NB-200001';
        await expectCorruptedStateRejected(
          selfTransferReceipt,
          expectedCode: 'invalid_transfer_receipt',
        );

        final invalidReceiptCurrency = validSchemaV1State();
        ((invalidReceiptCurrency['transferReceipts'] as Map)['trf-1']
                as Map)['currencyCode'] =
            123;
        await expectCorruptedStateRejected(
          invalidReceiptCurrency,
          expectedCode: 'invalid_transfer_receipt_currency',
        );

        final invalidReceiptTimestamp = validSchemaV1State();
        ((invalidReceiptTimestamp['transferReceipts'] as Map)['trf-1']
                as Map)['createdAtIso'] =
            '';
        await expectCorruptedStateRejected(
          invalidReceiptTimestamp,
          expectedCode: 'invalid_transfer_receipt_timestamp',
        );
      },
    );

    test(
      'permits legacy 2-decimal currencies (USD, EUR, GBP, SAR) without fractionalDigits and rejects non-2-decimal or unknown legacy records',
      () async {
        for (final legacyTwoDecimal in const ['USD', 'EUR', 'GBP', 'SAR']) {
          final state = validSchemaV1State();
          final demoAccount = (state['accounts'] as Map)['NB-100001'] as Map;
          demoAccount['currencyCode'] = legacyTwoDecimal;
          demoAccount.remove('fractionalDigits');

          final account = (state['accounts'] as Map)['NB-200001'] as Map;
          account['currencyCode'] = legacyTwoDecimal;
          account.remove('fractionalDigits');

          final demoTx =
              ((state['transactionsByAccount'] as Map)['NB-100001'] as List)[0]
                  as Map;
          demoTx['currencyCode'] = legacyTwoDecimal;
          demoTx.remove('fractionalDigits');

          final tx =
              ((state['transactionsByAccount'] as Map)['NB-200001'] as List)[0]
                  as Map;
          tx['currencyCode'] = legacyTwoDecimal;
          tx.remove('fractionalDigits');

          final receipt = (state['transferReceipts'] as Map)['trf-1'] as Map;
          receipt['currencyCode'] = legacyTwoDecimal;
          receipt.remove('fractionalDigits');

          final currencyStore = MockBankStore(
            box: box,
            config: MockBankConfig(
              currencyCode: legacyTwoDecimal,
              initialUserBalance: Money.fromMinorUnits(
                500000,
                currencyCode: legacyTwoDecimal,
              ),
              demoRecipientAccountId: 'NB-100001',
              demoRecipientInitialBalance: Money.fromMinorUnits(
                100000,
                currencyCode: legacyTwoDecimal,
              ),
            ),
          );

          await box.put(MockBankStore.stateKey, state);
          await currencyStore.initialize();
          final readBack = await currencyStore.readState();
          expect(
            ((readBack['accounts'] as Map)['NB-200001'] as Map)['currencyCode'],
            legacyTwoDecimal,
          );
          expect(
            ((readBack['accounts'] as Map)['NB-200001'] as Map).containsKey(
              'fractionalDigits',
            ),
            isFalse,
          );
        }

        for (final nonTwoDecimal in const ['KWD', 'JPY', 'CLF']) {
          final legacyAccountState = validSchemaV1State();
          final account =
              (legacyAccountState['accounts'] as Map)['NB-200001'] as Map;
          account['currencyCode'] = nonTwoDecimal;
          account.remove('fractionalDigits');
          await expectCorruptedStateRejected(
            legacyAccountState,
            expectedCode: 'invalid_account_currency',
          );

          final legacyTxState = validSchemaV1State();
          final tx =
              ((legacyTxState['transactionsByAccount'] as Map)['NB-200001']
                      as List)[0]
                  as Map;
          tx['currencyCode'] = nonTwoDecimal;
          tx.remove('fractionalDigits');
          await expectCorruptedStateRejected(
            legacyTxState,
            expectedCode: 'invalid_transaction_currency',
          );

          final legacyReceiptState = validSchemaV1State();
          final receipt =
              (legacyReceiptState['transferReceipts'] as Map)['trf-1'] as Map;
          receipt['currencyCode'] = nonTwoDecimal;
          receipt.remove('fractionalDigits');
          await expectCorruptedStateRejected(
            legacyReceiptState,
            expectedCode: 'invalid_transfer_receipt_currency',
          );
        }
      },
    );

    test(
      'rejects malformed, out-of-range, conflicting, or missing fractionalDigits across accounts, transactions, and transfer receipts',
      () async {
        const malformedPrecisions = <Object>['2', 2.5, true, -1, 5];

        for (final badPrecision in malformedPrecisions) {
          final accountState = validSchemaV1State();
          ((accountState['accounts'] as Map)['NB-200001']
                  as Map)['fractionalDigits'] =
              badPrecision;
          await expectCorruptedStateRejected(
            accountState,
            expectedCode: 'invalid_account_currency',
          );

          final txState = validSchemaV1State();
          (((txState['transactionsByAccount'] as Map)['NB-200001'] as List)[0]
                  as Map)['fractionalDigits'] =
              badPrecision;
          await expectCorruptedStateRejected(
            txState,
            expectedCode: 'invalid_transaction_currency',
          );

          final receiptState = validSchemaV1State();
          ((receiptState['transferReceipts'] as Map)['trf-1']
                  as Map)['fractionalDigits'] =
              badPrecision;
          await expectCorruptedStateRejected(
            receiptState,
            expectedCode: 'invalid_transfer_receipt_currency',
          );
        }

        // Conflicting registered precision across accounts, transactions, and transfer receipts.
        final conflictingAccount = validSchemaV1State();
        ((conflictingAccount['accounts'] as Map)['NB-200001'] as Map)
          ..['currencyCode'] = 'KWD'
          ..['fractionalDigits'] = 2;
        await expectCorruptedStateRejected(
          conflictingAccount,
          expectedCode: 'invalid_account_currency',
        );

        final conflictingTx = validSchemaV1State();
        (((conflictingTx['transactionsByAccount'] as Map)['NB-200001']
                  as List)[0]
              as Map)
          ..['currencyCode'] = 'USD'
          ..['fractionalDigits'] = 3;
        await expectCorruptedStateRejected(
          conflictingTx,
          expectedCode: 'invalid_transaction_currency',
        );

        final conflictingReceipt = validSchemaV1State();
        ((conflictingReceipt['transferReceipts'] as Map)['trf-1'] as Map)
          ..['currencyCode'] = 'KWD'
          ..['fractionalDigits'] = 2;
        await expectCorruptedStateRejected(
          conflictingReceipt,
          expectedCode: 'invalid_transfer_receipt_currency',
        );

        // Missing precision for unregistered currency across accounts, transactions, and transfer receipts.
        final unregisteredAccount = validSchemaV1State();
        ((unregisteredAccount['accounts'] as Map)['NB-200001'] as Map)
          ..['currencyCode'] = 'XYZ'
          ..remove('fractionalDigits');
        await expectCorruptedStateRejected(
          unregisteredAccount,
          expectedCode: 'invalid_account_currency',
        );

        final unregisteredTx = validSchemaV1State();
        (((unregisteredTx['transactionsByAccount'] as Map)['NB-200001']
                  as List)[0]
              as Map)
          ..['currencyCode'] = 'XYZ'
          ..remove('fractionalDigits');
        await expectCorruptedStateRejected(
          unregisteredTx,
          expectedCode: 'invalid_transaction_currency',
        );

        final unregisteredReceipt = validSchemaV1State();
        ((unregisteredReceipt['transferReceipts'] as Map)['trf-1'] as Map)
          ..['currencyCode'] = 'XYZ'
          ..remove('fractionalDigits');
        await expectCorruptedStateRejected(
          unregisteredReceipt,
          expectedCode: 'invalid_transfer_receipt_currency',
        );

        // Valid unregistered currency with explicit precision remains readable.
        final unregisteredWithPrecision = validSchemaV1State();
        for (final accKey in const ['NB-100001', 'NB-200001']) {
          final acc =
              (unregisteredWithPrecision['accounts'] as Map)[accKey] as Map;
          acc['currencyCode'] = 'XYZ';
          acc['fractionalDigits'] = 3;
          final tx =
              ((unregisteredWithPrecision['transactionsByAccount']
                          as Map)[accKey]
                      as List)[0]
                  as Map;
          tx['currencyCode'] = 'XYZ';
          tx['fractionalDigits'] = 3;
        }
        final customReceipt =
            (unregisteredWithPrecision['transferReceipts'] as Map)['trf-1']
                as Map;
        customReceipt['currencyCode'] = 'XYZ';
        customReceipt['fractionalDigits'] = 3;

        await box.put(MockBankStore.stateKey, unregisteredWithPrecision);
        final readCustom = await store.readState();
        expect(
          ((readCustom['accounts'] as Map)['NB-200001']
              as Map)['fractionalDigits'],
          3,
        );
      },
    );

    test(
      'rejects non-String map keys anywhere in persisted state without coercing them',
      () async {
        final topLevelNonStringKey = <dynamic, dynamic>{
          ...validSchemaV1State(),
          1: 'non-string-top-level-key',
        };
        await expectCorruptedStateRejected(
          topLevelNonStringKey,
          expectedCode: 'invalid_map_key',
        );

        final nestedNonStringKey = validSchemaV1State();
        nestedNonStringKey['users'] = <dynamic, dynamic>{
          42: <String, dynamic>{
            'id': '42',
            'username': 'NumericKeyUser',
            'normalizedUsername': 'numerickeyuser',
            'passwordHash': 'hash',
          },
        };
        await expectCorruptedStateRejected(
          nestedNonStringKey,
          expectedCode: 'invalid_map_key',
        );
      },
    );

    test(
      'rejects duplicate transaction IDs within one account or across different accounts',
      () async {
        final duplicateInSameAccount = validSchemaV1State();
        ((duplicateInSameAccount['transactionsByAccount'] as Map)['NB-200001']
                as List)
            .add(<String, dynamic>{
              'id': 'tx-1',
              'accountId': 'NB-200001',
              'type': 'deposit',
              'amountMinorUnits': 5000,
              'currencyCode': 'USD',
              'createdAtIso': '2026-11-19T12:10:00.000Z',
              'description': 'Deposit',
            });
        await expectCorruptedStateRejected(
          duplicateInSameAccount,
          expectedCode: 'duplicate_transaction_id',
        );

        final duplicateAcrossAccounts = validSchemaV1State();
        (((duplicateAcrossAccounts['transactionsByAccount'] as Map)['NB-100001']
                    as List)[0]
                as Map)['id'] =
            'tx-1';
        ((duplicateAcrossAccounts['transferReceipts'] as Map)['trf-1']
                as Map)['recipientTransactionId'] =
            'tx-1';
        await expectCorruptedStateRejected(
          duplicateAcrossAccounts,
          expectedCode: 'duplicate_transaction_id',
        );
      },
    );

    test(
      'rejects orphan transactions account, orphan account owner, and transaction currency mismatch with owning account',
      () async {
        final orphanTransactionsAccount = validSchemaV1State();
        (orphanTransactionsAccount['transactionsByAccount']
                as Map)['NB-999999'] =
            <dynamic>[];
        await expectCorruptedStateRejected(
          orphanTransactionsAccount,
          expectedCode: 'orphan_transactions_account',
        );

        final orphanAccountOwner = validSchemaV1State();
        ((orphanAccountOwner['accounts'] as Map)['NB-200001']
                as Map)['ownerUserId'] =
            'usr-missing';
        await expectCorruptedStateRejected(
          orphanAccountOwner,
          expectedCode: 'orphan_account_owner',
        );

        final txCurrencyMismatch = validSchemaV1State();
        (((txCurrencyMismatch['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['currencyCode'] =
            'EUR';
        await expectCorruptedStateRejected(
          txCurrencyMismatch,
          expectedCode: 'invalid_transaction_currency',
        );
      },
    );

    test(
      'rejects transfer receipts with missing accounts, missing transactions, wrong types, mismatched amounts/currencies/timestamps, or reused legs, and rejects orphan transfer legs',
      () async {
        // 7. Receipt referencing missing sender account.
        final missingSenderAccount = validSchemaV1State();
        ((missingSenderAccount['transferReceipts'] as Map)['trf-1']
                as Map)['senderAccountId'] =
            'NB-999999';
        await expectCorruptedStateRejected(
          missingSenderAccount,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 8. Receipt referencing missing recipient account.
        final missingRecipientAccount = validSchemaV1State();
        ((missingRecipientAccount['transferReceipts'] as Map)['trf-1']
                as Map)['recipientAccountId'] =
            'NB-999999';
        await expectCorruptedStateRejected(
          missingRecipientAccount,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 9. Receipt referencing missing sender transaction.
        final missingSenderTx = validSchemaV1State();
        ((missingSenderTx['transferReceipts'] as Map)['trf-1']
                as Map)['senderTransactionId'] =
            'tx-missing';
        await expectCorruptedStateRejected(
          missingSenderTx,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 10. Receipt referencing missing recipient transaction.
        final missingRecipientTx = validSchemaV1State();
        ((missingRecipientTx['transferReceipts'] as Map)['trf-1']
                as Map)['recipientTransactionId'] =
            'tx-missing';
        await expectCorruptedStateRejected(
          missingRecipientTx,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 11. Incorrect debit/credit transaction types (e.g. deposit used as sender leg, or withdrawal as recipient leg).
        final wrongSenderTxType = validSchemaV1State();
        (((wrongSenderTxType['transactionsByAccount'] as Map)['NB-200001']
                    as List)[0]
                as Map)['type'] =
            'deposit';
        await expectCorruptedStateRejected(
          wrongSenderTxType,
          expectedCode: 'invalid_transfer_receipt',
        );

        final wrongRecipientTxType = validSchemaV1State();
        (((wrongRecipientTxType['transactionsByAccount'] as Map)['NB-100001']
                    as List)[0]
                as Map)['type'] =
            'withdrawal';
        await expectCorruptedStateRejected(
          wrongRecipientTxType,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 12. Receipt amount mismatch with transaction legs.
        final amountMismatch = validSchemaV1State();
        ((amountMismatch['transferReceipts'] as Map)['trf-1']
                as Map)['amountMinorUnits'] =
            25000;
        await expectCorruptedStateRejected(
          amountMismatch,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 13. Receipt currency or precision mismatch with accounts/transactions.
        final receiptCurrencyMismatch = validSchemaV1State();
        ((receiptCurrencyMismatch['transferReceipts'] as Map)['trf-1']
                as Map)['currencyCode'] =
            'EUR';
        await expectCorruptedStateRejected(
          receiptCurrencyMismatch,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 14. Receipt timestamp mismatch with transaction legs.
        final timestampMismatch = validSchemaV1State();
        ((timestampMismatch['transferReceipts'] as Map)['trf-1']
                as Map)['createdAtIso'] =
            '2026-11-19T12:06:00.000Z';
        await expectCorruptedStateRejected(
          timestampMismatch,
          expectedCode: 'invalid_transfer_receipt',
        );

        // 15. Orphan transferDebit or transferCredit transaction without a receipt.
        final orphanTransferLegs = validSchemaV1State();
        (orphanTransferLegs['transferReceipts'] as Map).clear();
        await expectCorruptedStateRejected(
          orphanTransferLegs,
          expectedCode: 'orphan_transfer_transaction',
        );

        final extraOrphanCredit = validSchemaV1State();
        ((extraOrphanCredit['transactionsByAccount'] as Map)['NB-100001']
                as List)
            .add(<String, dynamic>{
              'id': 'tx-orphan-credit',
              'accountId': 'NB-100001',
              'type': 'transferCredit',
              'amountMinorUnits': 5000,
              'currencyCode': 'USD',
              'createdAtIso': '2026-11-19T12:10:00.000Z',
              'description': 'Orphan credit',
            });
        await expectCorruptedStateRejected(
          extraOrphanCredit,
          expectedCode: 'orphan_transfer_transaction',
        );

        // 16. Reusing one transaction in multiple receipts.
        final reusedLegState = validSchemaV1State();
        (reusedLegState['transferReceipts']
            as Map)['trf-2'] = <String, dynamic>{
          'transferId': 'trf-2',
          'senderAccountId': 'NB-200001',
          'recipientAccountId': 'NB-100001',
          'senderTransactionId': 'tx-1',
          'recipientTransactionId': 'tx-2',
          'amountMinorUnits': 10000,
          'currencyCode': 'USD',
          'createdAtIso': '2026-11-19T12:05:00.000Z',
        };
        await expectCorruptedStateRejected(
          reusedLegState,
          expectedCode: 'invalid_transfer_receipt',
        );
      },
    );

    test(
      'reinitializing a USD store with a KWD config rejects initialization with config_currency_mismatch and preserves persisted USD state',
      () async {
        final initialUsdState = validSchemaV1State();
        await box.put(MockBankStore.stateKey, initialUsdState);
        await store.initialize();

        final kwdStore = MockBankStore(
          box: box,
          config: MockBankConfig(
            currencyCode: 'KWD',
            initialUserBalance: Money.fromMinorUnits(
              5000000,
              currencyCode: 'KWD',
            ),
            demoRecipientAccountId: 'NB-100001',
            demoRecipientInitialBalance: Money.fromMinorUnits(
              1000000,
              currencyCode: 'KWD',
            ),
          ),
        );

        await expectLater(
          kwdStore.initialize(),
          throwsA(
            isA<MockBankStorageException>().having(
              (e) => e.code,
              'code',
              'config_currency_mismatch',
            ),
          ),
        );

        // Persisted USD state must remain completely untouched.
        final preservedState = await store.readState();
        expect(preservedState, equals(initialUsdState));
      },
    );
  });

  group('MockBankStore Phase 3.2 deterministic persistence write failure', () {
    test(
      'maps underlying Box.put FileSystemException and HiveError to write_failed without losing prior state or stalling queue',
      () async {
        final failingBox = _FailingWriteBox(box);
        final guardedStore = MockBankStore(box: failingBox, config: config);

        await guardedStore.initialize();

        failingBox.writeError = const FileSystemException(
          'Simulated disk full',
        );
        await expectLater(
          guardedStore.update<void>((state) {
            final demo =
                (state['accounts'] as Map<String, dynamic>)['NB-100001']
                    as Map<String, dynamic>;
            demo['balanceMinorUnits'] = 999999;
            return (nextState: state, result: null);
          }),
          throwsA(
            isA<MockBankStorageException>()
                .having((e) => e.code, 'code', 'write_failed')
                .having((e) => e.cause, 'cause', isA<FileSystemException>()),
          ),
        );

        // Prior persisted state in Hive must still hold the untouched original balance.
        expect(
          ((box.get(MockBankStore.stateKey)?['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          100000,
        );

        failingBox.writeError = HiveError('Simulated Hive write error');
        await expectLater(
          guardedStore.update<void>((state) {
            final demo =
                (state['accounts'] as Map<String, dynamic>)['NB-100001']
                    as Map<String, dynamic>;
            demo['balanceMinorUnits'] = 888888;
            return (nextState: state, result: null);
          }),
          throwsA(
            isA<MockBankStorageException>()
                .having((e) => e.code, 'code', 'write_failed')
                .having((e) => e.cause, 'cause', isA<HiveError>()),
          ),
        );

        // Clearing the write fault must leave the serialized queue completely healthy.
        failingBox.writeError = null;
        await guardedStore.update<void>((state) {
          final demo =
              (state['accounts'] as Map<String, dynamic>)['NB-100001']
                  as Map<String, dynamic>;
          demo['balanceMinorUnits'] = 140000;
          return (nextState: state, result: null);
        });

        final recovered = await guardedStore.readState();
        expect(
          ((recovered['accounts'] as Map)['NB-100001']
              as Map)['balanceMinorUnits'],
          140000,
        );
      },
    );
  });
}

class _FailingWriteBox implements Box<Map> {
  final Box<Map> _delegate;
  Object? writeError;

  _FailingWriteBox(this._delegate);

  @override
  Map? get(dynamic key, {Map? defaultValue}) =>
      _delegate.get(key, defaultValue: defaultValue);

  @override
  Future<void> put(dynamic key, Map value) async {
    final error = writeError;
    if (error != null) {
      throw error;
    }
    await _delegate.put(key, value);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
