import 'package:material_ui/material_ui.dart';

import '../../core/domain/entities/bank_transaction.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_glass_theme.dart';
import '../../core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';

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

  String _title(AppLocalizations l10n) {
    switch (transaction.type) {
      case BankTransactionType.deposit:
        return l10n.deposit;
      case BankTransactionType.withdrawal:
        return l10n.withdraw;
      case BankTransactionType.transferDebit:
      case BankTransactionType.transferCredit:
        return l10n.transfer;
    }
  }

  static String? _extractCounterparty(String raw, String prefix) {
    if (!raw.startsWith(prefix)) {
      return null;
    }
    final rest = raw.substring(prefix.length).trimLeft();
    if (rest.isEmpty) {
      return null;
    }
    return rest.split(RegExp(r'\s+')).first;
  }

  String? _counterpartyLine(AppLocalizations l10n) {
    final desc = transaction.description?.trim();
    if (desc == null || desc.isEmpty) {
      return null;
    }
    switch (transaction.type) {
      case BankTransactionType.transferDebit:
        final recipient = _extractCounterparty(desc, 'Transfer to ');
        return recipient == null ? null : l10n.transferTo(recipient);
      case BankTransactionType.transferCredit:
        final sender = _extractCounterparty(desc, 'Transfer from ');
        return sender == null ? null : l10n.transferFrom(sender);
      case BankTransactionType.deposit:
      case BankTransactionType.withdrawal:
        return null;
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
    final l10n = context.l10n;
    final glassTheme =
        Theme.of(context).extension<AppGlassTheme>() ?? AppGlassTheme.standard;
    final accentColor = _isIncoming ? AppColors.success : AppColors.danger;
    final formattedAmount =
        '${_isIncoming ? '+' : '-'}${transaction.amount.toString()}';
    final counterpartyLine = _counterpartyLine(l10n);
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
              crossAxisAlignment: CrossAxisAlignment.start,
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
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final title = Text(
                            _title(l10n),
                            style: AppTextStyles.cardTitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          );
                          final amountStyle = AppTextStyles.cardTitle.copyWith(
                            color: accentColor,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          );

                          // Keep the amount on the title row only when it
                          // fits on a single line next to a readable title;
                          // otherwise stack it underneath at full width so
                          // neither value is squeezed or truncated.
                          final amountPainter = TextPainter(
                            text: TextSpan(
                              text: formattedAmount,
                              style: amountStyle,
                            ),
                            textDirection: TextDirection.ltr,
                            textScaler: MediaQuery.textScalerOf(context),
                            maxLines: 1,
                          )..layout();
                          final amountWidth = amountPainter.width;
                          amountPainter.dispose();
                          final fitsInline =
                              amountWidth <= constraints.maxWidth * 0.6;

                          final amount = Text(
                            formattedAmount,
                            key: const ValueKey<String>('transactionAmount'),
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            softWrap: false,
                            style: amountStyle,
                          );

                          if (fitsInline) {
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: <Widget>[
                                Expanded(child: title),
                                const SizedBox(width: 8),
                                amount,
                              ],
                            );
                          }

                          // Stacked: the amount gets the full row width and is
                          // scaled down only if it still cannot fit, so the
                          // monetary value is never truncated.
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: <Widget>[
                              title,
                              const SizedBox(height: 2),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: amount,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                      if (counterpartyLine != null) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          counterpartyLine,
                          style: AppTextStyles.bodySecondary,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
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
                        textDirection: TextDirection.ltr,
                        style: AppTextStyles.caption,
                      ),
                    ],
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
