import 'dart:math';

/// Generates collision-resistant UUID v4 strings for idempotent financial
/// operations using [Random.secure].
final class IdempotencyKeyGenerator {
  IdempotencyKeyGenerator._();

  static final Random _secureRandom = Random.secure();

  /// Returns a new RFC 4122 version 4 UUID string.
  static String generate() {
    final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    return '${hex.substring(0, 8)}-'
        '${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}
