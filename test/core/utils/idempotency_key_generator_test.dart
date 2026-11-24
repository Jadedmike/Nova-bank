import 'package:bank_systm/core/utils/idempotency_key_generator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final uuidV4Pattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  group('IdempotencyKeyGenerator', () {
    test('generates non-empty RFC 4122 UUID v4 strings', () {
      final key = IdempotencyKeyGenerator.generate();

      expect(key, isNotEmpty);
      expect(uuidV4Pattern.hasMatch(key), isTrue);
    });

    test('generates distinct keys across consecutive invocations', () {
      final keys = List<String>.generate(
        64,
        (_) => IdempotencyKeyGenerator.generate(),
      );

      expect(keys.toSet(), hasLength(64));
      for (final key in keys) {
        expect(uuidV4Pattern.hasMatch(key), isTrue);
      }
    });
  });
}
