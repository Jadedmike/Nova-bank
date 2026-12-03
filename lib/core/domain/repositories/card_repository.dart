import '../../errors/result.dart';
import '../entities/virtual_card.dart';

/// Domain contract for reading, creating, and updating status of demonstrative
/// [VirtualCard] records owned by the currently authenticated user.
///
/// Implementations must enforce authenticated ownership, active account
/// verification, custom card limits, and idempotent mutation semantics without
/// ever storing plaintext CVVs.
abstract interface class CardRepository {
  /// Returns all [VirtualCard] records owned by the currently authenticated
  /// user, ordered consistently (creation order).
  Future<Result<List<VirtualCard>>> getCards();

  /// Creates a new user-defined custom [VirtualCard] linked to [accountId]
  /// with normalized [cardholderName], using [idempotencyKey] to guarantee
  /// safe retries without duplicates.
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  });

  /// Updates the lifecycle status of the owned virtual card [cardId] to
  /// [status] (`active` or `frozen`), using [idempotencyKey] to guarantee safe
  /// retries.
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  });
}
