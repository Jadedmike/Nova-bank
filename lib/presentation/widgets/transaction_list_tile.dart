import 'package:material_ui/material_ui.dart';

import '../../core/domain/entities/bank_transaction.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';

/// Displays an immutable [BankTransaction] ledger entry with direction-aware
/// semantic styling, deterministic timestamp formatting, and safe text wrapping.
class TransactionListTile extends StatelessWidget {
  /// Domain transaction record to render.
  final BankTransaction transaction;

  /// Optional tap callback for future inspection views.
  final VoidCallback? onTap;

  const TransactionListTile({super.key, required this.transaction, this.onTap});

  bool get _isIncoming =>
      transaction.type == BankTransactionType.deposit ||
      transaction.type == BankTransactionType.transferCredit;

  String get _title {
    switch (transaction.type) {
      case BankTransactionType.deposit:
        return 'Deposit';
      case BankTransactionType.withdrawal:
        return 'Withdraw';
      case BankTransactionType.transferDebit:
        final desc = transaction.description;
        if (desc != null && desc.startsWith('Transfer to ')) {
          return 'Transfer → ${desc.substring('Transfer to '.length)}';
        }
        return 'Transfer';
      case BankTransactionType.transferCredit:
        final desc = transaction.description;
        if (desc != null && desc.startsWith('Transfer from ')) {
          return 'Transfer ← ${desc.substring('Transfer from '.length)}';
        }
        return 'Transfer';
    }
  }

  static final RegExp _simpleTransferDescriptionPattern = RegExp(
    r'^Transfer (?:to|from) \S+$',
  );

  String? _resolveSubtitleDescription(String? rawDescription) {
    final trimmed = rawDescription?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return null;
    }
    final isTransfer =
        transaction.type == BankTransactionType.transferDebit ||
        transaction.type == BankTransactionType.transferCredit;
    if (isTransfer && _simpleTransferDescriptionPattern.hasMatch(trimmed)) {
      return null;
    }
    return trimmed;
  }

  /// Formats [timestamp] deterministically without external locale packages.
  static String formatTimestamp(DateTime timestamp) {
    final local = timestamp.toLocal();
    final year = local.year.toString().padLeft(4, '0');
    final month = local.month.toString().padLeft(2, '0');
    final day = local.day.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$year-$month-$day • $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;
    final accentColor = _isIncoming ? AppColors.success : AppColors.danger;
    final formattedAmount =
        '${_isIncoming ? '+' : '-'}${transaction.amount.toString()}';
    final subtitleDescription = _resolveSubtitleDescription(
      transaction.description,
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Ink(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  glassTheme.glassSurfaceStart,
                  glassTheme.glassSurfaceEnd,
                ],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: glassTheme.glassBorder),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: const BoxDecoration(
                    color: AppColors.background,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _isIncoming
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 20,
                    color: accentColor,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _title,
                        style: AppTextStyles.cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (subtitleDescription != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          subtitleDescription,
                          style: AppTextStyles.bodySecondary,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 4),
                      Text(
                        formatTimestamp(transaction.createdAt),
                        style: AppTextStyles.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    formattedAmount,
                    textAlign: TextAlign.end,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.cardTitle.copyWith(
                      color: accentColor,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
