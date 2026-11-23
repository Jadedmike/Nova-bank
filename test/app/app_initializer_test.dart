import 'dart:io';

import 'package:bank_systm/app/app_initializer.dart';
import 'package:bank_systm/app/providers/banking_providers.dart';
import 'package:bank_systm/core/constants/app_constants.dart';
import 'package:bank_systm/core/domain/money.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:bank_systm/data/mock_backend/mock_bank_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    await Hive.close();
    tempDir = await Directory.systemTemp.createTemp(
      'nova_bank_app_initializer_test_',
    );
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('AppInitializer.init', () {
    test(
      'opens typed mock state box, seeds approved USD configuration, and returns an initialized MockBankingApi',
      () async {
        final api = await AppInitializer.init(initFlutterHive: false);

        expect(Hive.isBoxOpen(AppConstants.mockBankStateBox), isTrue);

        final stateBox = Hive.box<Map>(AppConstants.mockBankStateBox);
        expect(stateBox.containsKey(MockBankStore.stateKey), isTrue);

        final rawState = stateBox.get(MockBankStore.stateKey)!;
        final accounts = rawState['accounts'] as Map;
        final demoAccount = accounts['NB-100001'] as Map;
        expect(demoAccount['id'], 'NB-100001');
        expect(demoAccount['currencyCode'], 'USD');
        expect(demoAccount['balanceMinorUnits'], 100000);
        expect(demoAccount['fractionalDigits'], 2);

        // Verify returned API is initialized and ready for use via Riverpod providers.
        final container = ProviderContainer(
          overrides: [mockBankingApiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);

        final authRepo = container.read(authRepositoryProvider);
        final accountRepo = container.read(accountRepositoryProvider);

        expect(await authRepo.hasRegisteredUsers(), const Success<bool>(false));

        final registerResult = await authRepo.register(
          username: 'Alice',
          password: 'secret123',
        );
        expect(registerResult.isSuccess, isTrue);

        final accountResult = await accountRepo.getCurrentAccount();
        expect(
          accountResult.valueOrNull?.balance,
          Money.fromMinorUnits(500000, currencyCode: 'USD'),
        );
      },
    );

    test(
      'propagates a StateError instead of silently ignoring MockBankingApi initialization failure',
      () async {
        final corruptedBox = await Hive.openBox<Map>(
          AppConstants.mockBankStateBox,
        );
        await corruptedBox.put(MockBankStore.stateKey, <String, dynamic>{
          'schemaVersion': 999,
          'activeSessionUserId': null,
          'users': <String, dynamic>{},
          'accounts': <String, dynamic>{},
          'transactionsByAccount': <String, dynamic>{},
          'transferReceipts': <String, dynamic>{},
        });
        await corruptedBox.close();

        await expectLater(
          AppInitializer.init(initFlutterHive: false),
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('MockBankingApi initialization failed during startup'),
            ),
          ),
        );
      },
    );
  });
}
