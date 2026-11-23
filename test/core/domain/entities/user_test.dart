import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('User', () {
    test('constructs and preserves id and username', () {
      final user = User(id: 'usr-001', username: 'alice');

      expect(user.id, 'usr-001');
      expect(user.username, 'alice');
    });

    test('implements value equality, hashCode, and toString', () {
      final a = User(id: 'usr-001', username: 'alice');
      final b = User(id: 'usr-001', username: 'alice');
      final differentId = User(id: 'usr-002', username: 'alice');
      final differentUsername = User(id: 'usr-001', username: 'bob');

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(differentId)));
      expect(a, isNot(equals(differentUsername)));
      expect(a.toString(), 'User(id: usr-001, username: alice)');
    });

    test('rejects empty and whitespace-only id or username', () {
      for (final invalid in ['', '   ', '\t\n']) {
        expect(
          () => User(id: invalid, username: 'alice'),
          throwsArgumentError,
        );
        expect(
          () => User(id: 'usr-001', username: invalid),
          throwsArgumentError,
        );
      }
    });
  });
}
