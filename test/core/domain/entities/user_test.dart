import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('User', () {
    test('constructs and preserves id, email, and optional username', () {
      final user = User(
        id: 'usr-001',
        email: 'alice@example.com',
        username: 'alice',
      );
      final emailOnly = User(id: 'usr-002', email: 'bob@example.com');
      final legacyUsernameOnly = User(id: 'usr-003', username: 'legacy_bob');

      expect(user.id, 'usr-001');
      expect(user.email, 'alice@example.com');
      expect(user.username, 'alice');
      expect(user.displayIdentity, 'alice@example.com');

      expect(emailOnly.email, 'bob@example.com');
      expect(emailOnly.username, isNull);
      expect(emailOnly.displayIdentity, 'bob@example.com');

      expect(legacyUsernameOnly.email, isNull);
      expect(legacyUsernameOnly.username, 'legacy_bob');
      expect(legacyUsernameOnly.displayIdentity, 'legacy_bob');
    });

    test('implements value equality, hashCode, and toString', () {
      final a = User(
        id: 'usr-001',
        email: 'alice@example.com',
        username: 'alice',
      );
      final b = User(
        id: 'usr-001',
        email: 'alice@example.com',
        username: 'alice',
      );
      final differentId = User(
        id: 'usr-002',
        email: 'alice@example.com',
        username: 'alice',
      );
      final differentEmail = User(
        id: 'usr-001',
        email: 'other@example.com',
        username: 'alice',
      );
      final differentUsername = User(
        id: 'usr-001',
        email: 'alice@example.com',
        username: 'bob',
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentId)));
      expect(a, isNot(equals(differentEmail)));
      expect(a, isNot(equals(differentUsername)));
      expect(
        a.toString(),
        'User(id: usr-001, email: alice@example.com, username: alice)',
      );
    });

    test(
      'rejects empty id, missing both email and username, or blank provided fields',
      () {
        for (final invalid in ['', '   ', '\t\n']) {
          expect(
            () => User(id: invalid, email: 'alice@example.com'),
            throwsArgumentError,
          );
          expect(
            () => User(id: 'usr-001', email: invalid),
            throwsArgumentError,
          );
          expect(
            () => User(id: 'usr-001', username: invalid),
            throwsArgumentError,
          );
        }
        expect(() => User(id: 'usr-001'), throwsArgumentError);
      },
    );
  });
}
