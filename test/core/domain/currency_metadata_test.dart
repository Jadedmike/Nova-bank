import 'package:bank_systm/core/domain/currency_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CurrencyMetadata registry and lookup', () {
    test(
      'contains expected initial ISO 4217-inspired currencies and scales',
      () {
        const expectedScales = <String, int>{
          'USD': 2,
          'EUR': 2,
          'GBP': 2,
          'SAR': 2,
          'KWD': 3,
          'BHD': 3,
          'OMR': 3,
          'JOD': 3,
          'TND': 3,
          'IQD': 3,
          'LYD': 3,
          'JPY': 0,
          'KRW': 0,
          'VND': 0,
          'CLF': 4,
          'UYW': 4,
        };

        expect(CurrencyMetadata.registry.length, expectedScales.length);
        for (final entry in expectedScales.entries) {
          final metadata = CurrencyMetadata.lookup(entry.key);
          expect(
            metadata,
            isNotNull,
            reason: '${entry.key} should be registered',
          );
          expect(metadata!.currencyCode, entry.key);
          expect(metadata.fractionalDigits, entry.value);
          expect(
            metadata.minorUnitsPerMajor,
            CurrencyMetadata.minorUnitsPerMajorFor(entry.value),
          );
        }
      },
    );

    test('exposes an unmodifiable registry map', () {
      expect(
        () => CurrencyMetadata.registry['XYZ'] = CurrencyMetadata(
          currencyCode: 'XYZ',
          fractionalDigits: 2,
        ),
        throwsUnsupportedError,
      );
    });

    test('normalizes currency codes and rejects invalid codes', () {
      expect(CurrencyMetadata.normalizeCurrencyCode('kwd'), 'KWD');
      expect(CurrencyMetadata.lookup('uSd')?.currencyCode, 'USD');
      expect(CurrencyMetadata.lookup('XYZ'), isNull);

      for (final invalid in const [
        '',
        'US',
        'USDT',
        '123',
        'US1',
        ' USD',
        'ÜSD',
      ]) {
        expect(
          () => CurrencyMetadata.normalizeCurrencyCode(invalid),
          throwsArgumentError,
          reason: 'Should reject invalid code "$invalid"',
        );
        expect(() => CurrencyMetadata.lookup(invalid), throwsArgumentError);
      }
    });
  });

  group('CurrencyMetadata resolution and precision rules', () {
    test(
      'accepts registered currencies without or with matching precision',
      () {
        final usdDefault = CurrencyMetadata.resolve(currencyCode: 'usd');
        final usdExplicit = CurrencyMetadata.resolve(
          currencyCode: 'USD',
          fractionalDigits: 2,
        );
        final kwd = CurrencyMetadata.resolve(
          currencyCode: 'kwd',
          fractionalDigits: 3,
        );
        final jpy = CurrencyMetadata.resolve(
          currencyCode: 'JPY',
          fractionalDigits: 0,
        );
        final clf = CurrencyMetadata.resolve(
          currencyCode: 'clf',
          fractionalDigits: 4,
        );

        expect(usdDefault, equals(usdExplicit));
        expect(usdDefault.minorUnitsPerMajor, 100);
        expect(kwd.fractionalDigits, 3);
        expect(kwd.minorUnitsPerMajor, 1000);
        expect(jpy.fractionalDigits, 0);
        expect(jpy.minorUnitsPerMajor, 1);
        expect(clf.fractionalDigits, 4);
        expect(clf.minorUnitsPerMajor, 10000);
      },
    );

    test('rejects conflicting explicit precision for known currencies', () {
      expect(
        () => CurrencyMetadata(currencyCode: 'USD', fractionalDigits: 3),
        throwsArgumentError,
      );
      expect(
        () => CurrencyMetadata(currencyCode: 'KWD', fractionalDigits: 2),
        throwsArgumentError,
      );
      expect(
        () => CurrencyMetadata(currencyCode: 'JPY', fractionalDigits: 2),
        throwsArgumentError,
      );
      expect(
        () => CurrencyMetadata(currencyCode: 'CLF', fractionalDigits: 3),
        throwsArgumentError,
      );
    });

    test('requires explicit precision for unregistered currencies', () {
      expect(() => CurrencyMetadata(currencyCode: 'XYZ'), throwsArgumentError);
      expect(
        () => CurrencyMetadata.resolve(currencyCode: 'abc'),
        throwsArgumentError,
      );

      for (var digits = 0; digits <= 4; digits++) {
        final custom = CurrencyMetadata(
          currencyCode: 'xyz',
          fractionalDigits: digits,
        );
        expect(custom.currencyCode, 'XYZ');
        expect(custom.fractionalDigits, digits);
      }
    });

    test('rejects fractional precision outside 0 through 4', () {
      for (final invalid in const [-1, 5, 6, 10]) {
        expect(
          () =>
              CurrencyMetadata(currencyCode: 'XYZ', fractionalDigits: invalid),
          throwsArgumentError,
        );
        expect(
          () => CurrencyMetadata.minorUnitsPerMajorFor(invalid),
          throwsArgumentError,
        );
      }
    });

    test('implements value equality, hashCode, and toString', () {
      final a = CurrencyMetadata(currencyCode: 'xyz', fractionalDigits: 3);
      final b = CurrencyMetadata(currencyCode: 'XYZ', fractionalDigits: 3);
      final diffScale = CurrencyMetadata(
        currencyCode: 'XYZ',
        fractionalDigits: 2,
      );
      final diffCode = CurrencyMetadata(
        currencyCode: 'ABC',
        fractionalDigits: 3,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(diffScale)));
      expect(a, isNot(equals(diffCode)));
      expect(
        a.toString(),
        'CurrencyMetadata(currencyCode: XYZ, fractionalDigits: 3)',
      );
    });
  });
}
