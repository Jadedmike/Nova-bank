/// Immutable ISO 4217-inspired currency precision metadata.
///
/// Maps known 3-letter currency codes deterministically to their canonical
/// fractional digit counts (`0` through `4`) without network requests or
/// floating-point calculations. Unregistered currencies require an explicit
/// fractional digit count rather than assuming `2`.
final class CurrencyMetadata {
  /// Minimum supported number of fractional decimal digits (`0`).
  static const int minFractionalDigits = 0;

  /// Maximum supported number of fractional decimal digits (`4`).
  static const int maxFractionalDigits = 4;

  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');
  static const List<int> _powersOfTen = <int>[1, 10, 100, 1000, 10000];

  static const Map<String, CurrencyMetadata> _registry =
      <String, CurrencyMetadata>{
        // Two fractional digits.
        'USD': CurrencyMetadata._(currencyCode: 'USD', fractionalDigits: 2),
        'EUR': CurrencyMetadata._(currencyCode: 'EUR', fractionalDigits: 2),
        'GBP': CurrencyMetadata._(currencyCode: 'GBP', fractionalDigits: 2),
        'SAR': CurrencyMetadata._(currencyCode: 'SAR', fractionalDigits: 2),
        // Three fractional digits.
        'KWD': CurrencyMetadata._(currencyCode: 'KWD', fractionalDigits: 3),
        'BHD': CurrencyMetadata._(currencyCode: 'BHD', fractionalDigits: 3),
        'OMR': CurrencyMetadata._(currencyCode: 'OMR', fractionalDigits: 3),
        'JOD': CurrencyMetadata._(currencyCode: 'JOD', fractionalDigits: 3),
        'TND': CurrencyMetadata._(currencyCode: 'TND', fractionalDigits: 3),
        'IQD': CurrencyMetadata._(currencyCode: 'IQD', fractionalDigits: 3),
        'LYD': CurrencyMetadata._(currencyCode: 'LYD', fractionalDigits: 3),
        // Zero fractional digits.
        'JPY': CurrencyMetadata._(currencyCode: 'JPY', fractionalDigits: 0),
        'KRW': CurrencyMetadata._(currencyCode: 'KRW', fractionalDigits: 0),
        'VND': CurrencyMetadata._(currencyCode: 'VND', fractionalDigits: 0),
        // Four fractional digits.
        'CLF': CurrencyMetadata._(currencyCode: 'CLF', fractionalDigits: 4),
        'UYW': CurrencyMetadata._(currencyCode: 'UYW', fractionalDigits: 4),
      };

  /// Unmodifiable registry of built-in currency metadata keyed by uppercase code.
  static final Map<String, CurrencyMetadata> registry =
      Map<String, CurrencyMetadata>.unmodifiable(_registry);

  /// Normalized uppercase 3-letter ASCII alphabetic currency code.
  final String currencyCode;

  /// Number of fractional decimal digits (`0` through `4`) for this currency.
  final int fractionalDigits;

  const CurrencyMetadata._({
    required this.currencyCode,
    required this.fractionalDigits,
  });

  /// Resolves immutable [CurrencyMetadata] for [currencyCode] and optional
  /// [fractionalDigits].
  factory CurrencyMetadata({
    required String currencyCode,
    int? fractionalDigits,
  }) {
    return resolve(
      currencyCode: currencyCode,
      fractionalDigits: fractionalDigits,
    );
  }

  /// Exact integer number of minor units per one major unit (`10^fractionalDigits`).
  int get minorUnitsPerMajor => _powersOfTen[fractionalDigits];

  /// Uppercases and validates [currencyCode] as exactly three ASCII letters.
  ///
  /// Throws an [ArgumentError] when [currencyCode] does not match `^[A-Z]{3}$`.
  static String normalizeCurrencyCode(String currencyCode) {
    final normalized = currencyCode.toUpperCase();
    if (!_currencyPattern.hasMatch(normalized)) {
      throw ArgumentError.value(
        currencyCode,
        'currencyCode',
        'Currency code must contain exactly 3 ASCII alphabetic characters.',
      );
    }
    return normalized;
  }

  /// Returns registered metadata for [currencyCode], or `null` if unregistered.
  ///
  /// Throws an [ArgumentError] if [currencyCode] is malformed.
  static CurrencyMetadata? lookup(String currencyCode) {
    return _registry[normalizeCurrencyCode(currencyCode)];
  }

  /// Resolves [CurrencyMetadata] for [currencyCode] and validates precision.
  ///
  /// Throws an [ArgumentError] if:
  /// - [currencyCode] is not three ASCII alphabetic characters.
  /// - [fractionalDigits] is outside `[0, 4]`.
  /// - [currencyCode] is registered and an explicit [fractionalDigits] disagrees.
  /// - [currencyCode] is unregistered and [fractionalDigits] is omitted.
  static CurrencyMetadata resolve({
    required String currencyCode,
    int? fractionalDigits,
  }) {
    final normalized = normalizeCurrencyCode(currencyCode);
    if (fractionalDigits != null) {
      _validateFractionalDigits(fractionalDigits);
    }

    final registered = _registry[normalized];
    if (registered != null) {
      if (fractionalDigits != null &&
          fractionalDigits != registered.fractionalDigits) {
        throw ArgumentError.value(
          fractionalDigits,
          'fractionalDigits',
          'Explicit fractionalDigits ($fractionalDigits) conflicts with '
              'registered precision (${registered.fractionalDigits}) for '
              '$normalized.',
        );
      }
      return registered;
    }

    if (fractionalDigits == null) {
      throw ArgumentError.value(
        normalized,
        'currencyCode',
        'Unregistered currency "$normalized" requires explicit '
            'fractionalDigits (0..4).',
      );
    }

    return CurrencyMetadata._(
      currencyCode: normalized,
      fractionalDigits: fractionalDigits,
    );
  }

  /// Returns `10^fractionalDigits` via exact integer lookup.
  static int minorUnitsPerMajorFor(int fractionalDigits) {
    _validateFractionalDigits(fractionalDigits);
    return _powersOfTen[fractionalDigits];
  }

  static void _validateFractionalDigits(int fractionalDigits) {
    if (fractionalDigits < minFractionalDigits ||
        fractionalDigits > maxFractionalDigits) {
      throw ArgumentError.value(
        fractionalDigits,
        'fractionalDigits',
        'Fractional digits must be between $minFractionalDigits and '
            '$maxFractionalDigits inclusive.',
      );
    }
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CurrencyMetadata &&
            other.currencyCode == currencyCode &&
            other.fractionalDigits == fractionalDigits);
  }

  @override
  int get hashCode => Object.hash(currencyCode, fractionalDigits);

  @override
  String toString() =>
      'CurrencyMetadata(currencyCode: $currencyCode, '
      'fractionalDigits: $fractionalDigits)';
}
