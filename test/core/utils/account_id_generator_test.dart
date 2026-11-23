import 'package:bank_systm/core/utils/account_id_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AccountIdGenerator.generate', () {
    test('starts with NB- prefix', () {
      final accountId = AccountIdGenerator.generate();

      expect(accountId, startsWith('NB-'));
    });

    test('has exactly 9 characters', () {
      final accountId = AccountIdGenerator.generate();

      expect(accountId, hasLength(9));
    });

    test('matches NB- followed by 6 digits starting with 1-9', () {
      final accountId = AccountIdGenerator.generate();

      expect(accountId, matches(RegExp(r'^NB-[1-9]\d{5}$')));
    });

    test('has parsed numeric suffix between 100000 and 999999 inclusive', () {
      final accountId = AccountIdGenerator.generate();
      final numericSuffix = int.parse(accountId.substring(3));

      expect(numericSuffix, inInclusiveRange(100000, 999999));
    });

    test('maintains format and numeric range across a batch of 100 calls', () {
      final pattern = RegExp(r'^NB-[1-9]\d{5}$');

      for (var i = 0; i < 100; i++) {
        final accountId = AccountIdGenerator.generate();
        final numericSuffix = int.parse(accountId.substring(3));

        expect(accountId, startsWith('NB-'));
        expect(accountId, hasLength(9));
        expect(accountId, matches(pattern));
        expect(numericSuffix, inInclusiveRange(100000, 999999));
      }
    });
  });
}
