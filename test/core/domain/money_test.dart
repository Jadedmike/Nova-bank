import 'package:bank_systm/core/domain/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Money construction and currency validation', () {
    test('constructs from minor units and exposes sign predicates', () {
      final positive = Money.fromMinorUnits(500025, currencyCode: 'USD');
      final zero = Money.zero(currencyCode: 'USD');
      final negative = Money.fromMinorUnits(-50, currencyCode: 'USD');

      expect(positive.minorUnits, 500025);
      expect(positive.currencyCode, 'USD');
      expect(positive.isPositive, isTrue);
      expect(positive.isZero, isFalse);
      expect(positive.isNegative, isFalse);

      expect(zero.minorUnits, 0);
      expect(zero.isZero, isTrue);
      expect(zero.isPositive, isFalse);
      expect(zero.isNegative, isFalse);

      expect(negative.minorUnits, -50);
      expect(negative.isNegative, isTrue);
      expect(negative.isZero, isFalse);
      expect(negative.isPositive, isFalse);
    });

    test('normalizes lowercase and mixed-case currency codes to uppercase', () {
      final usd = Money.fromMinorUnits(100, currencyCode: 'usd');
      final eur = Money.fromMinorUnits(200, currencyCode: 'eUr');
      final parsed = Money.tryParseMajorUnits('10.00', currencyCode: 'gbp');

      expect(usd.currencyCode, 'USD');
      expect(eur.currencyCode, 'EUR');
      expect(parsed?.currencyCode, 'GBP');
    });

    test('rejects invalid currency codes in constructors and parsers', () {
      const invalidCodes = ['', 'US', 'USDT', '123', 'US1', ' USD', 'ÜSD'];

      for (final code in invalidCodes) {
        expect(
          () => Money.fromMinorUnits(100, currencyCode: code),
          throwsArgumentError,
          reason: 'fromMinorUnits should reject "$code"',
        );
        expect(
          () => Money.zero(currencyCode: code),
          throwsArgumentError,
          reason: 'zero should reject "$code"',
        );
        expect(
          () => Money.tryParseMajorUnits('10.00', currencyCode: code),
          throwsArgumentError,
          reason: 'tryParseMajorUnits should reject "$code"',
        );
      }
    });

    test(
      'accepts JS-safe min/max minor units and rejects out-of-range values',
      () {
        final maxMoney = Money.fromMinorUnits(
          Money.maxSafeMinorUnits,
          currencyCode: 'USD',
        );
        final minMoney = Money.fromMinorUnits(
          Money.minSafeMinorUnits,
          currencyCode: 'USD',
        );

        expect(maxMoney.minorUnits, 9007199254740991);
        expect(minMoney.minorUnits, -9007199254740991);

        expect(
          () => Money.fromMinorUnits(
            Money.maxSafeMinorUnits + 1,
            currencyCode: 'USD',
          ),
          throwsRangeError,
        );
        expect(
          () => Money.fromMinorUnits(
            Money.minSafeMinorUnits - 1,
            currencyCode: 'USD',
          ),
          throwsRangeError,
        );
      },
    );
  });

  group('Money.tryParseMajorUnits', () {
    test(
      'parses whole-number major unit strings strictly using integer math',
      () {
        expect(
          Money.tryParseMajorUnits('0', currencyCode: 'USD'),
          Money.fromMinorUnits(0, currencyCode: 'USD'),
        );
        expect(
          Money.tryParseMajorUnits('125', currencyCode: 'EUR'),
          Money.fromMinorUnits(12500, currencyCode: 'EUR'),
        );
        expect(
          Money.tryParseMajorUnits('5000', currencyCode: 'SAR'),
          Money.fromMinorUnits(500000, currencyCode: 'SAR'),
        );
      },
    );

    test(
      'parses two-digit fractional amounts and trimmed surrounding spaces',
      () {
        expect(
          Money.tryParseMajorUnits('12.34', currencyCode: 'USD'),
          Money.fromMinorUnits(1234, currencyCode: 'USD'),
        );
        expect(
          Money.tryParseMajorUnits('0.05', currencyCode: 'USD'),
          Money.fromMinorUnits(5, currencyCode: 'USD'),
        );
        expect(
          Money.tryParseMajorUnits('  25.50  ', currencyCode: 'GBP'),
          Money.fromMinorUnits(2550, currencyCode: 'GBP'),
        );
      },
    );

    test('pads a single fractional digit to two minor-unit places', () {
      expect(
        Money.tryParseMajorUnits('12.5', currencyCode: 'USD'),
        Money.fromMinorUnits(1250, currencyCode: 'USD'),
      );
      expect(
        Money.tryParseMajorUnits('0.1', currencyCode: 'USD'),
        Money.fromMinorUnits(10, currencyCode: 'USD'),
      );
      expect(
        Money.tryParseMajorUnits('-0.5', currencyCode: 'USD'),
        Money.fromMinorUnits(-50, currencyCode: 'USD'),
      );
    });

    test('parses negative amounts and normalizes negative zero', () {
      final negative = Money.tryParseMajorUnits('-12.34', currencyCode: 'USD');
      final negativeZero = Money.tryParseMajorUnits(
        '-0.00',
        currencyCode: 'USD',
      );

      expect(negative, Money.fromMinorUnits(-1234, currencyCode: 'USD'));
      expect(negative?.isNegative, isTrue);

      expect(negativeZero, Money.fromMinorUnits(0, currencyCode: 'USD'));
      expect(negativeZero?.isZero, isTrue);
    });

    test('returns null for invalid strings and excessive decimal places', () {
      const invalidInputs = [
        '',
        '   ',
        'abc',
        'NaN',
        'Infinity',
        '-Infinity',
        '1e3',
        '10.123',
        '0.001',
        '10.',
        '.50',
        '1,000.00',
        r'$10.00',
        '+10.00',
        '--5',
        '10.0.0',
      ];

      for (final input in invalidInputs) {
        expect(
          Money.tryParseMajorUnits(input, currencyCode: 'USD'),
          isNull,
          reason: 'tryParseMajorUnits should return null for "$input"',
        );
      }
    });

    test(
      'handles JS-safe 53-bit integer boundaries without precision loss and returns null on overflow',
      () {
        const maxValid = '90071992547409.91';
        const minValid = '-90071992547409.91';
        const maxOverflow = '90071992547409.92';
        const minOverflow = '-90071992547409.92';

        final parsedMax = Money.tryParseMajorUnits(
          maxValid,
          currencyCode: 'USD',
        );
        final parsedMin = Money.tryParseMajorUnits(
          minValid,
          currencyCode: 'USD',
        );

        expect(parsedMax?.minorUnits, Money.maxSafeMinorUnits);
        expect(parsedMax?.toMajorUnitsString(), maxValid);
        expect(parsedMin?.minorUnits, Money.minSafeMinorUnits);
        expect(parsedMin?.toMajorUnitsString(), minValid);
        expect(
          Money.tryParseMajorUnits(maxOverflow, currencyCode: 'USD'),
          isNull,
        );
        expect(
          Money.tryParseMajorUnits(minOverflow, currencyCode: 'USD'),
          isNull,
        );
        expect(
          Money.tryParseMajorUnits(
            '999999999999999999999999.99',
            currencyCode: 'USD',
          ),
          isNull,
        );
      },
    );
  });

  group('Money arithmetic', () {
    test('adds and subtracts without floating-point precision drift', () {
      final tenCents = Money.tryParseMajorUnits('0.10', currencyCode: 'USD')!;
      final twentyCents = Money.tryParseMajorUnits(
        '0.20',
        currencyCode: 'USD',
      )!;
      final thirtyCents = Money.tryParseMajorUnits(
        '0.30',
        currencyCode: 'USD',
      )!;
      final fiveThousand = Money.tryParseMajorUnits(
        '5000.00',
        currencyCode: 'USD',
      )!;

      final sum = tenCents.add(twentyCents);
      expect(sum, thirtyCents);
      expect(sum.minorUnits, 30);
      expect(tenCents + twentyCents, thirtyCents);

      final remaining = fiveThousand.subtract(tenCents) - twentyCents;
      expect(remaining.minorUnits, 499970);
      expect(remaining.toMajorUnitsString(), '4999.70');

      // Operands must remain immutable.
      expect(tenCents.minorUnits, 10);
      expect(twentyCents.minorUnits, 20);
      expect(fiveThousand.minorUnits, 500000);
    });

    test('supports negative arithmetic results', () {
      final balance = Money.fromMinorUnits(100, currencyCode: 'EUR');
      final debit = Money.fromMinorUnits(250, currencyCode: 'EUR');

      final result = balance.subtract(debit);

      expect(result.minorUnits, -150);
      expect(result.isNegative, isTrue);
      expect(result.toMajorUnitsString(), '-1.50');
    });

    test(
      'rejects addition and subtraction across different currency codes',
      () {
        final usd = Money.fromMinorUnits(1000, currencyCode: 'USD');
        final eur = Money.fromMinorUnits(500, currencyCode: 'EUR');

        expect(() => usd.add(eur), throwsArgumentError);
        expect(() => usd + eur, throwsArgumentError);
        expect(() => usd.subtract(eur), throwsArgumentError);
        expect(() => usd - eur, throwsArgumentError);
      },
    );

    test(
      'preserves exact precision at safe boundary and throws RangeError on overflow',
      () {
        final nearMax = Money.fromMinorUnits(
          Money.maxSafeMinorUnits - 1,
          currencyCode: 'USD',
        );
        final nearMin = Money.fromMinorUnits(
          Money.minSafeMinorUnits + 1,
          currencyCode: 'USD',
        );
        final maxMoney = Money.fromMinorUnits(
          Money.maxSafeMinorUnits,
          currencyCode: 'USD',
        );
        final minMoney = Money.fromMinorUnits(
          Money.minSafeMinorUnits,
          currencyCode: 'USD',
        );
        final oneCent = Money.fromMinorUnits(1, currencyCode: 'USD');

        final exactMax = nearMax.add(oneCent);
        expect(exactMax, equals(maxMoney));
        expect(exactMax.toMajorUnitsString(), '90071992547409.91');

        final exactMin = nearMin.subtract(oneCent);
        expect(exactMin, equals(minMoney));
        expect(exactMin.toMajorUnitsString(), '-90071992547409.91');

        expect(() => maxMoney.add(oneCent), throwsRangeError);
        expect(() => minMoney.subtract(oneCent), throwsRangeError);
      },
    );
  });

  group('Money equality, hashCode, and formatting', () {
    test('implements value equality and consistent hashCode', () {
      final a = Money.fromMinorUnits(1250, currencyCode: 'usd');
      final b = Money.tryParseMajorUnits('12.5', currencyCode: 'USD')!;
      final differentAmount = Money.fromMinorUnits(1251, currencyCode: 'USD');
      final differentCurrency = Money.fromMinorUnits(1250, currencyCode: 'EUR');

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentAmount)));
      expect(a, isNot(equals(differentCurrency)));
    });

    test(
      'formats major units and toString without hardcoding currency symbols',
      () {
        expect(
          Money.fromMinorUnits(0, currencyCode: 'JPY').toString(),
          'JPY 0',
        );
        expect(
          Money.fromMinorUnits(-50, currencyCode: 'eur').toString(),
          'EUR -0.50',
        );
        expect(
          Money.fromMinorUnits(
            500005,
            currencyCode: 'GBP',
          ).toMajorUnitsString(),
          '5000.05',
        );
        expect(
          Money.fromMinorUnits(
            Money.minSafeMinorUnits,
            currencyCode: 'USD',
          ).toMajorUnitsString(),
          '-90071992547409.91',
        );
      },
    );
  });

  group('Money multi-currency precision support (Phase 3.3)', () {
    test(
      'supports USD 2-decimal parsing, formatting, and precision getters',
      () {
        final parsed = Money.tryParseMajorUnits('12.5', currencyCode: 'USD')!;

        expect(parsed.minorUnits, 1250);
        expect(parsed.fractionalDigits, 2);
        expect(parsed.minorUnitsPerMajor, 100);
        expect(parsed.toMajorUnitsString(), '12.50');
        expect(parsed.toString(), 'USD 12.50');
        expect(Money.tryParseMajorUnits('12.345', currencyCode: 'USD'), isNull);
      },
    );

    test('supports KWD and other 3-decimal currencies', () {
      for (final code in const [
        'KWD',
        'BHD',
        'OMR',
        'JOD',
        'TND',
        'IQD',
        'LYD',
      ]) {
        final zero = Money.zero(currencyCode: code);
        expect(zero.fractionalDigits, 3);
        expect(zero.minorUnitsPerMajor, 1000);
        expect(zero.toString(), '$code 0.000');
      }

      expect(
        Money.tryParseMajorUnits('12.500', currencyCode: 'kwd'),
        Money.fromMinorUnits(12500, currencyCode: 'KWD'),
      );
      expect(
        Money.tryParseMajorUnits('12.5', currencyCode: 'KWD'),
        Money.fromMinorUnits(12500, currencyCode: 'KWD'),
      );
      expect(
        Money.tryParseMajorUnits('12.34', currencyCode: 'KWD'),
        Money.fromMinorUnits(12340, currencyCode: 'KWD'),
      );
      expect(
        Money.tryParseMajorUnits('0.005', currencyCode: 'KWD'),
        Money.fromMinorUnits(5, currencyCode: 'KWD'),
      );
      expect(
        Money.tryParseMajorUnits('-0.005', currencyCode: 'KWD')?.toString(),
        'KWD -0.005',
      );
      expect(
        Money.tryParseMajorUnits('-0.000', currencyCode: 'KWD'),
        Money.zero(currencyCode: 'KWD'),
      );
      expect(
        Money.fromMinorUnits(12500, currencyCode: 'KWD').toString(),
        'KWD 12.500',
      );
      expect(Money.tryParseMajorUnits('12.3456', currencyCode: 'KWD'), isNull);
    });

    test('supports JPY, KRW, and VND zero-decimal parsing and formatting', () {
      for (final code in const ['JPY', 'KRW', 'VND']) {
        final amount = Money.tryParseMajorUnits('500', currencyCode: code)!;
        expect(amount.minorUnits, 500);
        expect(amount.fractionalDigits, 0);
        expect(amount.minorUnitsPerMajor, 1);
        expect(amount.toMajorUnitsString(), '500');
        expect(amount.toString(), '$code 500');
        expect(Money.tryParseMajorUnits('500.1', currencyCode: code), isNull);
        expect(Money.tryParseMajorUnits('500.0', currencyCode: code), isNull);
      }

      expect(
        Money.tryParseMajorUnits('-50', currencyCode: 'JPY')?.toString(),
        'JPY -50',
      );
      expect(
        Money.tryParseMajorUnits('-0', currencyCode: 'JPY'),
        Money.zero(currencyCode: 'JPY'),
      );
    });

    test('supports CLF and UYW four-decimal parsing and formatting', () {
      final clf = Money.fromMinorUnits(12345, currencyCode: 'CLF');
      expect(clf.fractionalDigits, 4);
      expect(clf.minorUnitsPerMajor, 10000);
      expect(clf.toMajorUnitsString(), '1.2345');
      expect(clf.toString(), 'CLF 1.2345');

      final parsedClf = Money.tryParseMajorUnits('1.2345', currencyCode: 'clf');
      expect(parsedClf, equals(clf));

      final parsedUyw = Money.tryParseMajorUnits('1.2', currencyCode: 'UYW');
      expect(parsedUyw?.minorUnits, 12000);
      expect(parsedUyw?.toString(), 'UYW 1.2000');

      final smallNeg = Money.tryParseMajorUnits('-0.0005', currencyCode: 'CLF');
      expect(smallNeg?.minorUnits, -5);
      expect(smallNeg?.toString(), 'CLF -0.0005');

      expect(Money.tryParseMajorUnits('1.23456', currencyCode: 'CLF'), isNull);
    });

    test(
      'requires explicit precision for unknown currencies and rejects conflicts or out-of-range scales',
      () {
        // Unregistered currency without precision must fail rather than assuming 2.
        expect(
          () => Money.fromMinorUnits(100, currencyCode: 'XYZ'),
          throwsArgumentError,
        );
        expect(() => Money.zero(currencyCode: 'XYZ'), throwsArgumentError);
        expect(
          () => Money.tryParseMajorUnits('1.00', currencyCode: 'XYZ'),
          throwsArgumentError,
        );

        // Unregistered currency with explicit precision succeeds across 0..4.
        final xyzZero = Money.tryParseMajorUnits(
          '42',
          currencyCode: 'XYZ',
          fractionalDigits: 0,
        )!;
        final xyzThree = Money.tryParseMajorUnits(
          '42.5',
          currencyCode: 'xyz',
          fractionalDigits: 3,
        )!;
        expect(xyzZero.toString(), 'XYZ 42');
        expect(xyzThree.toString(), 'XYZ 42.500');
        expect(xyzThree.minorUnits, 42500);

        // Registered currency with conflicting explicit precision must fail.
        expect(
          () => Money.fromMinorUnits(
            100,
            currencyCode: 'USD',
            fractionalDigits: 3,
          ),
          throwsArgumentError,
        );
        expect(
          () => Money.zero(currencyCode: 'KWD', fractionalDigits: 2),
          throwsArgumentError,
        );
        expect(
          () => Money.tryParseMajorUnits(
            '500',
            currencyCode: 'JPY',
            fractionalDigits: 2,
          ),
          throwsArgumentError,
        );

        // Invalid precision outside 0..4 must fail.
        for (final invalidDigits in const [-1, 5, 9]) {
          expect(
            () => Money.fromMinorUnits(
              100,
              currencyCode: 'XYZ',
              fractionalDigits: invalidDigits,
            ),
            throwsArgumentError,
          );
          expect(
            () => Money.tryParseMajorUnits(
              '1',
              currencyCode: 'XYZ',
              fractionalDigits: invalidDigits,
            ),
            throwsArgumentError,
          );
        }
      },
    );

    test(
      'validates matching currency code AND precision in arithmetic and equality',
      () {
        final kwdOneFil = Money.tryParseMajorUnits(
          '0.001',
          currencyCode: 'KWD',
        )!;
        final kwdTwoFils = Money.tryParseMajorUnits(
          '0.002',
          currencyCode: 'KWD',
        )!;
        final kwdSum = kwdOneFil + kwdTwoFils;
        expect(kwdSum.minorUnits, 3);
        expect(kwdSum.toString(), 'KWD 0.003');

        final kwdBalance = Money.tryParseMajorUnits(
          '5000',
          currencyCode: 'KWD',
        )!;
        expect((kwdBalance - kwdOneFil).toString(), 'KWD 4999.999');

        final clfA = Money.tryParseMajorUnits('1.2345', currencyCode: 'CLF')!;
        final clfB = Money.tryParseMajorUnits('0.0005', currencyCode: 'CLF')!;
        expect((clfA + clfB).toString(), 'CLF 1.2350');

        // Different currencies must fail arithmetic and equality.
        final usd100 = Money.fromMinorUnits(100, currencyCode: 'USD');
        final kwd100 = Money.fromMinorUnits(100, currencyCode: 'KWD');
        expect(usd100 == kwd100, isFalse);
        expect(() => usd100.add(kwd100), throwsArgumentError);
        expect(() => usd100.subtract(kwd100), throwsArgumentError);

        // Same unregistered currency code with differing fractional precision must fail equality and arithmetic.
        final xyzScale2 = Money.fromMinorUnits(
          100,
          currencyCode: 'XYZ',
          fractionalDigits: 2,
        );
        final xyzScale3 = Money.fromMinorUnits(
          100,
          currencyCode: 'XYZ',
          fractionalDigits: 3,
        );
        expect(xyzScale2 == xyzScale3, isFalse);
        expect(() => xyzScale2.add(xyzScale3), throwsArgumentError);
        expect(() => xyzScale2 + xyzScale3, throwsArgumentError);
        expect(() => xyzScale2.subtract(xyzScale3), throwsArgumentError);
        expect(() => xyzScale2 - xyzScale3, throwsArgumentError);
      },
    );

    test(
      'enforces JS-safe integer bounds and bidirectional overflow across multi-currency scales',
      () {
        // KWD (3 decimals) safe boundaries.
        const kwdMax = '9007199254740.991';
        const kwdMin = '-9007199254740.991';
        final parsedKwdMax = Money.tryParseMajorUnits(
          kwdMax,
          currencyCode: 'KWD',
        )!;
        final parsedKwdMin = Money.tryParseMajorUnits(
          kwdMin,
          currencyCode: 'KWD',
        )!;
        expect(parsedKwdMax.minorUnits, Money.maxSafeMinorUnits);
        expect(parsedKwdMax.toMajorUnitsString(), kwdMax);
        expect(parsedKwdMin.minorUnits, Money.minSafeMinorUnits);
        expect(parsedKwdMin.toMajorUnitsString(), kwdMin);
        expect(
          Money.tryParseMajorUnits('9007199254740.992', currencyCode: 'KWD'),
          isNull,
        );
        expect(
          Money.tryParseMajorUnits('-9007199254740.992', currencyCode: 'KWD'),
          isNull,
        );

        // JPY (0 decimals) safe boundaries.
        final parsedJpyMax = Money.tryParseMajorUnits(
          '9007199254740991',
          currencyCode: 'JPY',
        )!;
        final parsedJpyMin = Money.tryParseMajorUnits(
          '-9007199254740991',
          currencyCode: 'JPY',
        )!;
        expect(parsedJpyMax.minorUnits, Money.maxSafeMinorUnits);
        expect(parsedJpyMin.minorUnits, Money.minSafeMinorUnits);
        expect(
          Money.tryParseMajorUnits('9007199254740992', currencyCode: 'JPY'),
          isNull,
        );
        expect(
          Money.tryParseMajorUnits('-9007199254740992', currencyCode: 'JPY'),
          isNull,
        );

        // CLF (4 decimals) safe boundaries.
        expect(
          Money.tryParseMajorUnits(
            '900719925474.0991',
            currencyCode: 'CLF',
          )?.minorUnits,
          Money.maxSafeMinorUnits,
        );
        expect(
          Money.tryParseMajorUnits('-900719925474.0992', currencyCode: 'CLF'),
          isNull,
        );

        // Bidirectional addition and subtraction overflow checks.
        final posFil = Money.fromMinorUnits(1, currencyCode: 'KWD');
        final negFil = Money.fromMinorUnits(-1, currencyCode: 'KWD');
        expect(() => parsedKwdMax.add(posFil), throwsRangeError);
        expect(() => parsedKwdMin.add(negFil), throwsRangeError);
        expect(() => parsedKwdMin.subtract(posFil), throwsRangeError);
        expect(() => parsedKwdMax.subtract(negFil), throwsRangeError);
      },
    );
  });
}
