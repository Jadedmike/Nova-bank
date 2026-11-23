import 'package:bank_systm/core/utils/hash_helper.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('HashHelper.hashPassword', () {
    test('matches known SHA-256 vector for empty string', () {
      expect(
        HashHelper.hashPassword(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('matches known SHA-256 vector for abc', () {
      expect(
        HashHelper.hashPassword('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
    });

    test('matches known SHA-256 vector for secret123', () {
      expect(
        HashHelper.hashPassword('secret123'),
        'fcf730b6d95236ecd3c9fc2d92d7b6b2bb061514961aec041d6c7a7192f592e4',
      );
    });

    test('produces identical outputs for identical inputs', () {
      final firstHash = HashHelper.hashPassword('myPassword1');
      final secondHash = HashHelper.hashPassword('myPassword1');

      expect(firstHash, equals(secondHash));
      expect(firstHash, isNot('myPassword1'));
    });

    test('returns exactly 64 lowercase hexadecimal characters', () {
      final hash = HashHelper.hashPassword('any-password');

      expect(hash, hasLength(64));
      expect(hash, matches(RegExp(r'^[0-9a-f]{64}$')));
    });

    test('produces different hashes for case-sensitive inputs', () {
      final upperHash = HashHelper.hashPassword('Secret123');
      final lowerHash = HashHelper.hashPassword('secret123');

      expect(upperHash, isNot(equals(lowerHash)));
    });

    test('changes hash when trailing whitespace is added', () {
      final trimmedHash = HashHelper.hashPassword('secret123');
      final trailingSpaceHash = HashHelper.hashPassword('secret123 ');

      expect(trimmedHash, isNot(equals(trailingSpaceHash)));
    });

    test('produces a valid deterministic hash for non-ASCII UTF-8 input', () {
      final firstHash = HashHelper.hashPassword('pässwörd🔒');
      final secondHash = HashHelper.hashPassword('pässwörd🔒');

      expect(firstHash, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(firstHash, equals(secondHash));
    });
  });
}
