import 'package:bank_systm/core/domain/entities/registration_result.dart';
import 'package:bank_systm/core/domain/entities/user.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RegistrationResult', () {
    test(
      'RegistrationAuthenticated preserves User equality, hashCode, and toString',
      () {
        final user = User(id: 'usr-1', email: 'alice@example.com');
        final a = RegistrationAuthenticated(user);
        final b = RegistrationAuthenticated(
          User(id: 'usr-1', email: 'alice@example.com'),
        );
        final c = RegistrationAuthenticated(
          User(id: 'usr-2', email: 'bob@example.com'),
        );

        expect(a.user, equals(user));
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(c)));
        expect(a.toString(), contains('RegistrationAuthenticated'));
      },
    );

    test(
      'RegistrationConfirmationRequired preserves email equality, hashCode, and toString',
      () {
        const a = RegistrationConfirmationRequired(email: 'alice@example.com');
        const b = RegistrationConfirmationRequired(email: 'alice@example.com');
        const c = RegistrationConfirmationRequired(email: 'bob@example.com');

        expect(a.email, 'alice@example.com');
        expect(a, equals(b));
        expect(a.hashCode, equals(b.hashCode));
        expect(a, isNot(equals(c)));
        expect(a.toString(), contains('alice@example.com'));
      },
    );

    test('supports exhaustive pattern matching over both variants', () {
      String describe(RegistrationResult result) => switch (result) {
        RegistrationAuthenticated(:final user) => 'auth:${user.id}',
        RegistrationConfirmationRequired(:final email) => 'confirm:$email',
      };

      expect(
        describe(
          RegistrationAuthenticated(
            User(id: 'usr-1', email: 'alice@example.com'),
          ),
        ),
        'auth:usr-1',
      );
      expect(
        describe(
          const RegistrationConfirmationRequired(email: 'alice@example.com'),
        ),
        'confirm:alice@example.com',
      );
    });
  });
}
