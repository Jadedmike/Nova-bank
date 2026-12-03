import 'package:bank_systm/core/domain/entities/virtual_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final createdAt = DateTime.utc(2026, 12, 3, 0, 30);
  final updatedAt = DateTime.utc(2026, 12, 3, 1, 0);

  group('VirtualCard', () {
    test(
      'constructs a valid default virtual card with null cardholderName',
      () {
        final card = VirtualCard(
          id: '3c3864a9-4cf2-4042-81e0-082695c3a118',
          ownerUserId: '82625459-dfe7-4667-8741-9191e129ff89',
          accountId: '795cabaa-6e00-419e-a748-243cd5c37a8f',
          kind: VirtualCardKind.defaultCard,
          displayNumber: 'NV-DEMO-9238-8955',
          last4: '8955',
          expiryMonth: 12,
          expiryYear: 2030,
          createdAt: createdAt,
        );

        expect(card.kind, VirtualCardKind.defaultCard);
        expect(card.cardholderName, isNull);
        expect(card.showsCardholderName, isFalse);
        expect(card.status, VirtualCardStatus.active);
        expect(card.displayNumber, 'NV-DEMO-9238-8955');
        expect(card.maskedDisplayNumber, 'NV-DEMO-••••-8955');
        expect(card.formattedExpiry, '12/30');
        expect(card.updatedAt, createdAt);
      },
    );

    test(
      'constructs a valid custom virtual card including international names',
      () {
        final card = VirtualCard(
          id: '11111111-1111-4111-8111-111111111111',
          ownerUserId: 'user-1',
          accountId: 'acc-1',
          kind: VirtualCardKind.custom,
          cardholderName: 'أحمد نوفا',
          displayNumber: 'NV-DEMO-0042-1234',
          last4: '1234',
          expiryMonth: 3,
          expiryYear: 2029,
          status: VirtualCardStatus.frozen,
          createdAt: createdAt,
          updatedAt: updatedAt,
        );

        expect(card.kind, VirtualCardKind.custom);
        expect(card.cardholderName, 'أحمد نوفا');
        expect(card.showsCardholderName, isTrue);
        expect(card.status, VirtualCardStatus.frozen);
        expect(card.maskedDisplayNumber, 'NV-DEMO-••••-1234');
        expect(card.formattedExpiry, '03/29');
        expect(card.updatedAt, updatedAt);
      },
    );

    test('rejects invalid cardholder names for default and custom cards', () {
      // Default card must not have a cardholder name.
      expect(
        () => VirtualCard(
          id: 'card-1',
          ownerUserId: 'user-1',
          accountId: 'acc-1',
          kind: VirtualCardKind.defaultCard,
          cardholderName: 'Alice Nova',
          displayNumber: 'NV-DEMO-1234-5678',
          last4: '5678',
          expiryMonth: 6,
          expiryYear: 2030,
          createdAt: createdAt,
        ),
        throwsArgumentError,
      );

      // Custom card must have a non-null, trimmed, valid 2..64 char name.
      expect(
        () => VirtualCard(
          id: 'card-2',
          ownerUserId: 'user-1',
          accountId: 'acc-1',
          kind: VirtualCardKind.custom,
          cardholderName: null,
          displayNumber: 'NV-DEMO-1234-5678',
          last4: '5678',
          expiryMonth: 6,
          expiryYear: 2030,
          createdAt: createdAt,
        ),
        throwsArgumentError,
      );

      final invalidCustomNames = <String>[
        '',
        '   ',
        'A',
        ' Alice',
        'Alice ',
        '\u00A0Alice',
        'A' * 65,
        'Alice\u0007Nova',
        'Alice\u001FNova',
        'Alice\u007FNova',
        'Alice\u200BNova',
        'Alice\u200CNova',
        'Alice\u200DNova',
        'Alice\uFEFFNova',
        'Alice\u0000Nova',
      ];

      for (final badName in invalidCustomNames) {
        expect(
          () => VirtualCard(
            id: 'card-bad',
            ownerUserId: 'user-1',
            accountId: 'acc-1',
            kind: VirtualCardKind.custom,
            cardholderName: badName,
            displayNumber: 'NV-DEMO-1234-5678',
            last4: '5678',
            expiryMonth: 6,
            expiryYear: 2030,
            createdAt: createdAt,
          ),
          throwsArgumentError,
          reason: 'Expected ArgumentError for cardholderName="$badName"',
        );
      }

      // Boundary lengths 2 and 64 are valid.
      expect(VirtualCard.isValidCardholderName('Al'), isTrue);
      expect(VirtualCard.isValidCardholderName('A' * 64), isTrue);
      expect(
        VirtualCard.normalizeCardholderName('\u00A0  Alice Nova \u3000'),
        'Alice Nova',
      );
    });

    test('validates synthetic displayNumber format and last4 consistency', () {
      for (final badNumber in <String>[
        '4111111111111111',
        '5100-0000-0000-0000',
        'NV-DEMO-123-4567',
        'NV-DEMO-1234-567A',
        'NB-DEMO-1234-5678',
        '',
      ]) {
        expect(
          () => VirtualCard(
            id: 'card-num',
            ownerUserId: 'user-1',
            accountId: 'acc-1',
            kind: VirtualCardKind.defaultCard,
            displayNumber: badNumber,
            last4: '5678',
            expiryMonth: 12,
            expiryYear: 2030,
            createdAt: createdAt,
          ),
          throwsArgumentError,
          reason: 'Expected ArgumentError for displayNumber="$badNumber"',
        );
      }

      for (final badLast4 in <String>['9999', '567', '56789', '567A', '']) {
        expect(
          () => VirtualCard(
            id: 'card-last4',
            ownerUserId: 'user-1',
            accountId: 'acc-1',
            kind: VirtualCardKind.defaultCard,
            displayNumber: 'NV-DEMO-1234-5678',
            last4: badLast4,
            expiryMonth: 12,
            expiryYear: 2030,
            createdAt: createdAt,
          ),
          throwsArgumentError,
          reason: 'Expected ArgumentError for last4="$badLast4"',
        );
      }
    });

    test('validates expiryMonth and expiryYear bounds', () {
      for (final badMonth in <int>[0, -1, 13]) {
        expect(
          () => VirtualCard(
            id: 'card-exp-m',
            ownerUserId: 'user-1',
            accountId: 'acc-1',
            kind: VirtualCardKind.defaultCard,
            displayNumber: 'NV-DEMO-1234-5678',
            last4: '5678',
            expiryMonth: badMonth,
            expiryYear: 2030,
            createdAt: createdAt,
          ),
          throwsArgumentError,
        );
      }

      for (final badYear in <int>[2024, 2101]) {
        expect(
          () => VirtualCard(
            id: 'card-exp-y',
            ownerUserId: 'user-1',
            accountId: 'acc-1',
            kind: VirtualCardKind.defaultCard,
            displayNumber: 'NV-DEMO-1234-5678',
            last4: '5678',
            expiryMonth: 12,
            expiryYear: badYear,
            createdAt: createdAt,
          ),
          throwsArgumentError,
        );
      }
    });

    test(
      'derives deterministic 3-digit display-only demoCvv and omits it from toString',
      () {
        final cardA1 = VirtualCard(
          id: '3c3864a9-4cf2-4042-81e0-082695c3a118',
          ownerUserId: 'user-1',
          accountId: 'acc-1',
          kind: VirtualCardKind.defaultCard,
          displayNumber: 'NV-DEMO-9238-8955',
          last4: '8955',
          expiryMonth: 12,
          expiryYear: 2030,
          createdAt: createdAt,
        );
        final cardA2 = cardA1.copyWith(status: VirtualCardStatus.frozen);
        final cardB = cardA1.copyWith(
          id: 'd1111111-1111-4111-8111-111111111111',
        );

        expect(cardA1.demoCvv, matches(RegExp(r'^[1-9][0-9]{2}$')));
        expect(cardA1.demoCvv, equals(cardA2.demoCvv));
        expect(cardB.demoCvv, matches(RegExp(r'^[1-9][0-9]{2}$')));
        expect(cardA1.demoCvv, isNot(equals(cardB.demoCvv)));

        final debugText = cardA1.toString();
        expect(debugText, contains('NV-DEMO-••••-8955'));
        expect(debugText, isNot(contains('NV-DEMO-9238-8955')));
        expect(debugText, isNot(contains(cardA1.demoCvv)));
      },
    );

    test('supports copyWith, value equality, and hashCode', () {
      final a = VirtualCard(
        id: 'card-eq-1',
        ownerUserId: 'user-1',
        accountId: 'acc-1',
        kind: VirtualCardKind.custom,
        cardholderName: 'Alice Nova',
        displayNumber: 'NV-DEMO-1111-2222',
        last4: '2222',
        expiryMonth: 5,
        expiryYear: 2030,
        createdAt: createdAt,
      );
      final b = a.copyWith();
      final frozen = a.copyWith(status: VirtualCardStatus.frozen);
      final asDefault = a.copyWith(
        kind: VirtualCardKind.defaultCard,
        clearCardholderName: true,
      );

      expect(a, equals(b));
      expect(a.hashCode, equals(b.hashCode));
      expect(a, isNot(equals(frozen)));
      expect(frozen.status, VirtualCardStatus.frozen);
      expect(asDefault.kind, VirtualCardKind.defaultCard);
      expect(asDefault.cardholderName, isNull);
    });
  });
}
