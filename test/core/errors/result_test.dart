import 'package:bank_systm/core/errors/banking_failure.dart';
import 'package:bank_systm/core/errors/result.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Result', () {
    test('Success stores and exposes its value', () {
      const result = Success<int>(42);

      expect(result.value, 42);
      expect(result.isSuccess, isTrue);
      expect(result.isFailure, isFalse);
      expect(result.valueOrNull, 42);
      expect(result.failureOrNull, isNull);
      expect(result, equals(const Success<int>(42)));
      expect(result.hashCode, equals(const Success<int>(42).hashCode));
      expect(result.toString(), 'Success(42)');
    });

    test('Failure stores and exposes its BankingFailure', () {
      const failure = NotFoundFailure(resource: 'account', identifier: 'NB-1');
      const result = Failure<String>(failure);

      expect(result.failure, failure);
      expect(result.isSuccess, isFalse);
      expect(result.isFailure, isTrue);
      expect(result.valueOrNull, isNull);
      expect(result.failureOrNull, failure);
      expect(result, equals(const Failure<String>(failure)));
      expect(result.hashCode, equals(const Failure<String>(failure).hashCode));
      expect(
        result.toString(),
        'Failure(NotFoundFailure(resource: account, identifier: NB-1))',
      );
    });

    test('supports exhaustive Dart 3 pattern matching', () {
      String describe(Result<String> result) => switch (result) {
        Success<String>(:final value) => 'ok:$value',
        Failure<String>(:final failure) => 'err:${failure.runtimeType}',
      };

      expect(describe(const Success<String>('NB-123456')), 'ok:NB-123456');
      expect(
        describe(const Failure<String>(UnauthenticatedFailure())),
        'err:UnauthenticatedFailure',
      );
    });

    test(
      'supports Result<void> for operations without return data such as logout',
      () {
        Future<Result<void>> simulateLogout({required bool shouldFail}) async {
          if (shouldFail) {
            return const Failure<void>(
              StorageFailure(operation: 'clear_session'),
            );
          }
          return Result.voidSuccess;
        }

        expect(const Success<void>(null), equals(Result.voidSuccess));
        expect(Result.voidSuccess.isSuccess, isTrue);
        expect(Result.voidSuccess.isFailure, isFalse);
        expect(Result.voidSuccess.failureOrNull, isNull);

        expect(() async {
          final ok = await simulateLogout(shouldFail: false);
          final outcome = switch (ok) {
            Success<void>() => 'logged_out',
            Failure<void>(:final failure) => 'failed:$failure',
          };
          expect(outcome, 'logged_out');

          final err = await simulateLogout(shouldFail: true);
          final failedOutcome = switch (err) {
            Success<void>() => 'logged_out',
            Failure<void>(:final failure) => failure,
          };
          expect(
            failedOutcome,
            const StorageFailure(operation: 'clear_session'),
          );
        }(), completes);
      },
    );
  });
}
