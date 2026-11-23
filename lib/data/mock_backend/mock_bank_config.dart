import '../../core/domain/currency_metadata.dart';
import '../../core/domain/money.dart';

/// Immutable configuration for the persistent mock banking backend.
///
/// Requires explicit currency and initial balances so the mock backend never
/// assumes a default currency or hardcodes a currency symbol.
final class MockBankConfig {
  /// Non-user system owner identifier for the seeded demo recipient account.
  static const String demoRecipientOwnerId = 'system-demo-recipient';

  /// Normalized uppercase 3-letter currency code shared across the mock bank.
  final String currencyCode;

  /// Starting balance credited to newly registered users.
  final Money initialUserBalance;

  /// Stable account ID of the pre-seeded demo recipient account.
  final String demoRecipientAccountId;

  /// Initial balance assigned to the seeded demo recipient account.
  final Money demoRecipientInitialBalance;

  const MockBankConfig._({
    required this.currencyCode,
    required this.initialUserBalance,
    required this.demoRecipientAccountId,
    required this.demoRecipientInitialBalance,
  });

  /// Creates a validated [MockBankConfig].
  ///
  /// Throws an [ArgumentError] if [currencyCode] is invalid, if
  /// [demoRecipientAccountId] is empty, or if any [Money] value is negative or
  /// uses a different currency or precision than the configured currency.
  factory MockBankConfig({
    required String currencyCode,
    required Money initialUserBalance,
    required String demoRecipientAccountId,
    Money? demoRecipientInitialBalance,
  }) {
    final normalizedCurrency = CurrencyMetadata.normalizeCurrencyCode(
      currencyCode,
    );

    final trimmedRecipientId = demoRecipientAccountId.trim();
    if (trimmedRecipientId.isEmpty) {
      throw ArgumentError.value(
        demoRecipientAccountId,
        'demoRecipientAccountId',
        'Demo recipient account ID cannot be empty.',
      );
    }

    if (initialUserBalance.currencyCode != normalizedCurrency) {
      throw ArgumentError.value(
        initialUserBalance,
        'initialUserBalance',
        'initialUserBalance currency (${initialUserBalance.currencyCode}) '
            'must match configured currency ($normalizedCurrency).',
      );
    }

    final expectedCurrency = CurrencyMetadata.resolve(
      currencyCode: normalizedCurrency,
      fractionalDigits: initialUserBalance.fractionalDigits,
    );

    _validateConfiguredMoney(
      initialUserBalance,
      name: 'initialUserBalance',
      expectedCurrency: expectedCurrency,
    );

    final resolvedDemoBalance =
        demoRecipientInitialBalance ??
        Money.zero(
          currencyCode: expectedCurrency.currencyCode,
          fractionalDigits: expectedCurrency.fractionalDigits,
        );
    _validateConfiguredMoney(
      resolvedDemoBalance,
      name: 'demoRecipientInitialBalance',
      expectedCurrency: expectedCurrency,
    );

    return MockBankConfig._(
      currencyCode: normalizedCurrency,
      initialUserBalance: initialUserBalance,
      demoRecipientAccountId: trimmedRecipientId,
      demoRecipientInitialBalance: resolvedDemoBalance,
    );
  }

  /// Fractional digit scale configured for this mock bank instance.
  int get fractionalDigits => initialUserBalance.fractionalDigits;

  static void _validateConfiguredMoney(
    Money amount, {
    required String name,
    required CurrencyMetadata expectedCurrency,
  }) {
    if (amount.currencyCode != expectedCurrency.currencyCode) {
      throw ArgumentError.value(
        amount,
        name,
        '$name currency (${amount.currencyCode}) must match '
        'configured currency (${expectedCurrency.currencyCode}).',
      );
    }
    if (amount.fractionalDigits != expectedCurrency.fractionalDigits) {
      throw ArgumentError.value(
        amount,
        name,
        '$name precision (${amount.fractionalDigits}) must match '
        'configured precision (${expectedCurrency.fractionalDigits}).',
      );
    }
    if (amount.isNegative) {
      throw ArgumentError.value(amount, name, '$name cannot be negative.');
    }
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is MockBankConfig &&
            other.currencyCode == currencyCode &&
            other.initialUserBalance == initialUserBalance &&
            other.demoRecipientAccountId == demoRecipientAccountId &&
            other.demoRecipientInitialBalance == demoRecipientInitialBalance);
  }

  @override
  int get hashCode => Object.hash(
    currencyCode,
    initialUserBalance,
    demoRecipientAccountId,
    demoRecipientInitialBalance,
  );

  @override
  String toString() =>
      'MockBankConfig(currencyCode: $currencyCode, '
      'initialUserBalance: $initialUserBalance, '
      'demoRecipientAccountId: $demoRecipientAccountId, '
      'demoRecipientInitialBalance: $demoRecipientInitialBalance)';
}
