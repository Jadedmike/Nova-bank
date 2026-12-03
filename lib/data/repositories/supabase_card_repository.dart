import '../../core/domain/entities/virtual_card.dart';
import '../../core/domain/repositories/card_repository.dart';
import '../../core/errors/banking_failure.dart';
import '../../core/errors/result.dart';
import '../remote/datasources/supabase_card_datasource.dart';
import '../remote/supabase/supabase_error_mapper.dart';

/// Remote [CardRepository] backed by [SupabaseCardDataSource].
///
/// Enforces client-side input validation matching PostgreSQL constraints,
/// preserves caller-provided idempotency keys across retries, and maps remote
/// database errors through [SupabaseErrorMapper].
class SupabaseCardRepository implements CardRepository {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  final SupabaseCardDataSource _dataSource;

  const SupabaseCardRepository({required SupabaseCardDataSource dataSource})
    : _dataSource = dataSource;

  @override
  Future<Result<List<VirtualCard>>> getCards() async {
    try {
      final records = await _dataSource.getCards();
      return Success<List<VirtualCard>>(
        List<VirtualCard>.unmodifiable(
          records.map((record) => record.toDomain()),
        ),
      );
    } on Exception catch (error, stackTrace) {
      return Failure<List<VirtualCard>>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'get_cards',
        ),
      );
    }
  }

  @override
  Future<Result<VirtualCard>> createCustomCard({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  }) async {
    final trimmedAccountId = accountId.trim();
    if (!_uuidPattern.hasMatch(trimmedAccountId)) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'accountId', code: 'invalid'),
      );
    }

    final normalizedName = VirtualCard.normalizeCardholderName(cardholderName);
    if (!VirtualCard.isValidCardholderName(normalizedName)) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'cardholderName', code: 'invalid'),
      );
    }

    final trimmedKey = idempotencyKey.trim();
    if (!_uuidPattern.hasMatch(trimmedKey)) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
      );
    }

    try {
      final record = await _dataSource.createCustomCard(
        accountId: trimmedAccountId,
        cardholderName: normalizedName,
        idempotencyKey: trimmedKey,
      );
      return Success<VirtualCard>(record.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<VirtualCard>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'create_virtual_card',
        ),
      );
    }
  }

  @override
  Future<Result<VirtualCard>> setCardStatus({
    required String cardId,
    required VirtualCardStatus status,
    required String idempotencyKey,
  }) async {
    final trimmedCardId = cardId.trim();
    if (!_uuidPattern.hasMatch(trimmedCardId)) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'cardId', code: 'invalid'),
      );
    }

    if (status != VirtualCardStatus.active &&
        status != VirtualCardStatus.frozen) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'cardStatus', code: 'invalid'),
      );
    }

    final trimmedKey = idempotencyKey.trim();
    if (!_uuidPattern.hasMatch(trimmedKey)) {
      return const Failure<VirtualCard>(
        ValidationFailure(field: 'idempotencyKey', code: 'invalid'),
      );
    }

    try {
      final record = await _dataSource.setCardStatus(
        cardId: trimmedCardId,
        status: status.name,
        idempotencyKey: trimmedKey,
      );
      return Success<VirtualCard>(record.toDomain());
    } on Exception catch (error, stackTrace) {
      return Failure<VirtualCard>(
        SupabaseErrorMapper.mapDatabaseError(
          error,
          stackTrace,
          operation: 'set_virtual_card_status',
        ),
      );
    }
  }
}
