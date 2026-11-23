import 'currency_metadata.dart';

/// Immutable monetary value represented in exact integer minor units.
///
/// Storing [minorUnits] as an [int] avoids IEEE 754 floating-point precision
/// drift across arithmetic operations. Precision is governed per currency via
/// [CurrencyMetadata], supporting `0` through `4` fractional digits without
/// floating-point arithmetic or silent currency defaults.
final class Money {
  /// Maximum integer minor-unit value guaranteed exact on both native 64-bit
  /// VMs and Flutter Web JavaScript numbers (`Number.MAX_SAFE_INTEGER`).
  static const int maxSafeMinorUnits = 9007199254740991;

  /// Minimum integer minor-unit value guaranteed exact on both native 64-bit
  /// VMs and Flutter Web JavaScript numbers (`Number.MIN_SAFE_INTEGER`).
  static const int minSafeMinorUnits = -9007199254740991;

  static final BigInt _minSafeBigInt = BigInt.from(minSafeMinorUnits);
  static final BigInt _maxSafeBigInt = BigInt.from(maxSafeMinorUnits);

  static final List<RegExp> _majorUnitsPatterns = <RegExp>[
    RegExp(r'^(-)?(\d+)$'),
    RegExp(r'^(-)?(\d+)(?:\.(\d{1,1}))?$'),
    RegExp(r'^(-)?(\d+)(?:\.(\d{1,2}))?$'),
    RegExp(r'^(-)?(\d+)(?:\.(\d{1,3}))?$'),
    RegExp(r'^(-)?(\d+)(?:\.(\d{1,4}))?$'),
  ];

  /// Monetary amount in integer minor units (for example, cents or fils).
  final int minorUnits;

  /// Resolved currency code and fractional precision metadata.
  final CurrencyMetadata currency;

  const Money._({required this.minorUnits, required this.currency});

  /// Creates a [Money] value directly from integer [minorUnits] and an
  /// explicit 3-letter alphabetic [currencyCode].
  ///
  /// Supply [fractionalDigits] (`0..4`) for unregistered currencies. Registered
  /// currencies use their canonical precision automatically and reject
  /// conflicting [fractionalDigits] with an [ArgumentError].
  ///
  /// Throws a [RangeError] if [minorUnits] falls outside
  /// `[minSafeMinorUnits, maxSafeMinorUnits]`.
  factory Money.fromMinorUnits(
    int minorUnits, {
    required String currencyCode,
    int? fractionalDigits,
  }) {
    final metadata = CurrencyMetadata.resolve(
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
    );
    if (minorUnits < minSafeMinorUnits || minorUnits > maxSafeMinorUnits) {
      throw RangeError.range(
        minorUnits,
        minSafeMinorUnits,
        maxSafeMinorUnits,
        'minorUnits',
        'Monetary minor units must stay within JavaScript-safe integer bounds.',
      );
    }
    return Money._(minorUnits: minorUnits, currency: metadata);
  }

  /// Creates a zero-valued [Money] instance for [currencyCode].
  factory Money.zero({required String currencyCode, int? fractionalDigits}) {
    return Money.fromMinorUnits(
      0,
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
    );
  }

  /// Strictly parses a major-unit string (such as `'5000'`, `'12.5'`, or
  /// `'-0.750'`) into integer [minorUnits] without floating-point arithmetic.
  ///
  /// Throws an [ArgumentError] if [currencyCode] or [fractionalDigits] is
  /// invalid (including unregistered currencies without explicit precision).
  /// Returns `null` if [input] does not conform to the currency's fractional
  /// digit limit or if the parsed minor units exceed
  /// `[minSafeMinorUnits, maxSafeMinorUnits]`.
  static Money? tryParseMajorUnits(
    String input, {
    required String currencyCode,
    int? fractionalDigits,
  }) {
    final metadata = CurrencyMetadata.resolve(
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
    );
    final digits = metadata.fractionalDigits;
    final trimmed = input.trim();
    final match = _majorUnitsPatterns[digits].firstMatch(trimmed);
    if (match == null) {
      return null;
    }

    final isNegative = match.group(1) != null;
    final majorPart = BigInt.parse(match.group(2)!);
    final minorPart = digits == 0
        ? BigInt.zero
        : BigInt.parse((match.group(3) ?? '').padRight(digits, '0'));

    final unsignedMinorUnits =
        majorPart * BigInt.from(metadata.minorUnitsPerMajor) + minorPart;
    final signedMinorUnits = isNegative
        ? -unsignedMinorUnits
        : unsignedMinorUnits;

    if (signedMinorUnits < _minSafeBigInt ||
        signedMinorUnits > _maxSafeBigInt) {
      return null;
    }

    return Money._(minorUnits: signedMinorUnits.toInt(), currency: metadata);
  }

  /// Normalized uppercase 3-letter ISO-style alphabetic currency code.
  String get currencyCode => currency.currencyCode;

  /// Number of fractional decimal digits for this currency (`0` through `4`).
  int get fractionalDigits => currency.fractionalDigits;

  /// Exact integer minor units in one major unit (`10^fractionalDigits`).
  int get minorUnitsPerMajor => currency.minorUnitsPerMajor;

  /// Whether this monetary amount equals zero.
  bool get isZero => minorUnits == 0;

  /// Whether this monetary amount is strictly greater than zero.
  bool get isPositive => minorUnits > 0;

  /// Whether this monetary amount is strictly less than zero.
  bool get isNegative => minorUnits < 0;

  /// Returns the sum of `this` and [other] when both share the same currency
  /// code and fractional precision.
  ///
  /// Throws an [ArgumentError] on currency or precision mismatch and a
  /// [RangeError] if the sum exceeds `[minSafeMinorUnits, maxSafeMinorUnits]`.
  Money add(Money other) {
    _assertCompatibleCurrency(other);
    // Use BigInt to detect safe-integer boundary overflow before converting.
    final sum = BigInt.from(minorUnits) + BigInt.from(other.minorUnits);
    if (sum < _minSafeBigInt || sum > _maxSafeBigInt) {
      throw RangeError(
        'Monetary addition exceeded safe integer minor-unit bounds.',
      );
    }
    return Money._(minorUnits: sum.toInt(), currency: currency);
  }

  /// Returns `this` minus [other] when both share the same currency code and
  /// fractional precision.
  ///
  /// Throws an [ArgumentError] on currency or precision mismatch and a
  /// [RangeError] if the difference exceeds
  /// `[minSafeMinorUnits, maxSafeMinorUnits]`.
  Money subtract(Money other) {
    _assertCompatibleCurrency(other);
    // Use BigInt to detect safe-integer boundary overflow before converting.
    final difference = BigInt.from(minorUnits) - BigInt.from(other.minorUnits);
    if (difference < _minSafeBigInt || difference > _maxSafeBigInt) {
      throw RangeError(
        'Monetary subtraction exceeded safe integer minor-unit bounds.',
      );
    }
    return Money._(minorUnits: difference.toInt(), currency: currency);
  }

  /// Operator shorthand for [add].
  Money operator +(Money other) => add(other);

  /// Operator shorthand for [subtract].
  Money operator -(Money other) => subtract(other);

  /// Formats [minorUnits] in major units using this currency's exact
  /// [fractionalDigits] and no currency symbol (for example, `'-0.50'`,
  /// `'12.500'`, `'500'`, or `'1.2345'`).
  String toMajorUnitsString() {
    final absMinor = BigInt.from(minorUnits).abs();
    final sign = minorUnits < 0 ? '-' : '';
    if (fractionalDigits == 0) {
      return '$sign$absMinor';
    }
    final divisor = BigInt.from(minorUnitsPerMajor);
    final major = absMinor ~/ divisor;
    final minor = (absMinor % divisor).toInt();
    return '$sign$major.${minor.toString().padLeft(fractionalDigits, '0')}';
  }

  @override
  String toString() => '$currencyCode ${toMajorUnitsString()}';

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Money &&
            other.minorUnits == minorUnits &&
            other.currency == currency);
  }

  @override
  int get hashCode => Object.hash(minorUnits, currency);

  void _assertCompatibleCurrency(Money other) {
    if (currencyCode != other.currencyCode ||
        fractionalDigits != other.fractionalDigits) {
      throw ArgumentError(
        'Cannot perform arithmetic on incompatible currencies: '
        '$currencyCode (scale $fractionalDigits) vs '
        '${other.currencyCode} (scale ${other.fractionalDigits}).',
      );
    }
  }
}
