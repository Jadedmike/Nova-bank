import '../../core/domain/entities/virtual_card.dart';
import '../../core/domain/repositories/card_repository.dart';
import '../../core/errors/result.dart';
import '../mock_backend/mock_banking_api.dart';

/// Mock [CardRepository] backed by [MockBankingApi] for `BackendMode.mock`.
///
/// Mirrors [SupabaseCardRepository] semantics (default card auto-provisioning,
/// active account ownership checks, 5 non-closed custom card cap, freeze/unfreeze
/// transitions, and idempotent retries) without persisting plaintext CVVs.
class MockCardRepository implements CardRepository {
  final MockBankingApi _api;

  const MockCardRepository({required MockBankingApi api}) : _api = api;

  @override
  Future<Result<List<VirtualCard>>> getCards() {
    return _api.getCards();
  }

  @override
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) {
    return _api.createCustomCard(
      accountId: accountId,
      cardholderName: cardholderName,
      idempotencyKey: idempotencyKey,
    );
  }

  @override
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) {
    return _api.setCardStatus(
      cardId: cardId,
      status: status,
      idempotencyKey: idempotencyKey,
    );
  }
}
