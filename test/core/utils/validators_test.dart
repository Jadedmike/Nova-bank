import 'package:bank_systm/core/utils/validators.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Validators.validateUsername', () {
    test('returns empty error when username is empty', () {
      expect(Validators.validateUsername(''), 'Username cannot be empty');
    });

    test('returns empty error when username is whitespace only', () {
      expect(
        Validators.validateUsername('   \t\n '),
        'Username cannot be empty',
      );
    });

    test('returns minimum-length error for one-character username', () {
      expect(
        Validators.validateUsername('a'),
        'Username must be at least 3 characters',
      );
    });

    test('returns minimum-length error for two-character username', () {
      expect(
        Validators.validateUsername('ab'),
        'Username must be at least 3 characters',
      );
    });

    test('rejects padded two-character username after trimming', () {
      expect(
        Validators.validateUsername('  ab  '),
        'Username must be at least 3 characters',
      );
    });

    test('accepts username with exactly three trimmed characters', () {
      expect(Validators.validateUsername('abc'), isNull);
    });

    test('accepts padded three-character username after trimming', () {
      expect(Validators.validateUsername('  abc  '), isNull);
    });

    test('accepts typical longer username', () {
      expect(Validators.validateUsername('nova_user_01'), isNull);
    });
  });

  group('Validators.validatePassword', () {
    test('returns empty error when password is empty', () {
      expect(Validators.validatePassword(''), 'Password cannot be empty');
    });

    test('returns minimum-length error for five-character password', () {
      expect(
        Validators.validatePassword('12345'),
        'Password must be at least 6 characters',
      );
    });

    test('accepts password with exactly six characters', () {
      expect(Validators.validatePassword('123456'), isNull);
    });

    test('returns minimum-length error for three spaces', () {
      expect(
        Validators.validatePassword('   '),
        'Password must be at least 6 characters',
      );
    });

    test('returns null for six spaces matching current untrimmed behavior', () {
      expect(Validators.validatePassword('      '), isNull);
    });

    test('accepts typical longer password', () {
      expect(Validators.validatePassword('P@ssw0rd!2026'), isNull);
    });
  });

  group('Validators.normalizeEmail', () {
    test('trims surrounding whitespace and converts to lowercase', () {
      expect(
        Validators.normalizeEmail('  Alice.Smith+Nova@Example.COM \t'),
        'alice.smith+nova@example.com',
      );
    });
  });

  group('Validators.validateEmail', () {
    test('returns empty error when email is empty or whitespace only', () {
      expect(Validators.validateEmail(''), 'Email cannot be empty');
      expect(Validators.validateEmail('   \t\n '), 'Email cannot be empty');
    });

    test('returns format error for malformed email addresses', () {
      const invalidEmails = <String>[
        'alice',
        'alice@',
        '@example.com',
        'alice@example',
        'alice@example.',
        'alice@.com',
        'alice smith@example.com',
        'alice@sub..example.com',
      ];

      for (final email in invalidEmails) {
        expect(
          Validators.validateEmail(email),
          'Enter a valid email address',
          reason: 'Expected "$email" to be rejected',
        );
      }
    });

    test('accepts valid email addresses including padded mixed-case input', () {
      expect(Validators.validateEmail('alice@example.com'), isNull);
      expect(
        Validators.validateEmail('  Alice.Smith+1@sub.example.co  '),
        isNull,
      );
    });
  });
}
