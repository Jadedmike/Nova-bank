import 'package:material_ui/material_ui.dart';

import '../../../../core/domain/money.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/idempotency_key_generator.dart';
import '../../../../l10n/l10n.dart';
import '../../../layout/responsive_content.dart';

/// Two-step Transfer dialog (editable form → review/confirmation step).
///
/// Owns its [TextEditingController]s, review state, inline error state,
/// and idempotency key lifecycle (reused on retry, rotated on edit after
/// failure).
class TransferDialog extends StatefulWidget {
  final String availableBalance;
  final String currencyCode;
  final int fractionalDigits;
  final Future<String?> Function(
    String rawRecipientId,
    String rawAmount,
    String idempotencyKey,
  )
  onSend;

  const TransferDialog({
    super.key,
    required this.availableBalance,
    required this.currencyCode,
    required this.fractionalDigits,
    required this.onSend,
  });

  @override
  State<TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<TransferDialog> {
  late final TextEditingController _accountController;
  late final TextEditingController _amountController;
  late String _idempotencyKey;
  bool _isSubmitting = false;
  bool _isReviewing = false;
  bool _rotateKeyOnEdit = false;
  String _reviewRecipient = '';
  String _reviewAmount = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _accountController = TextEditingController();
    _amountController = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  void _handleInputChanged(String _) {
    if (_rotateKeyOnEdit) {
      _idempotencyKey = IdempotencyKeyGenerator.generate();
      _rotateKeyOnEdit = false;
    }
    if (_errorMessage != null) {
      setState(() {
        _errorMessage = null;
      });
    }
  }

  void _handleProceedToReview() {
    if (_isSubmitting) return;
    final recipient = _accountController.text.trim();
    final parsedAmount = Money.tryParseMajorUnits(
      _amountController.text.trim(),
      currencyCode: widget.currencyCode,
      fractionalDigits: widget.fractionalDigits,
    );

    if (recipient.isEmpty || parsedAmount == null || !parsedAmount.isPositive) {
      setState(() {
        _errorMessage = context.l10n.errorEnterValidData;
      });
      return;
    }

    setState(() {
      _errorMessage = null;
      _isReviewing = true;
      _reviewRecipient = recipient;
      _reviewAmount = parsedAmount.toString();
    });
  }

  void _handleBackToEdit() {
    if (_isSubmitting) return;
    setState(() {
      _isReviewing = false;
      _reviewRecipient = '';
      _reviewAmount = '';
      _errorMessage = null;
    });
  }

  Future<void> _handleConfirmTransfer() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    String? error;
    try {
      error = await widget.onSend(
        _reviewRecipient,
        _amountController.text,
        _idempotencyKey,
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          if (error != null) {
            _isReviewing = false;
            _reviewRecipient = '';
            _reviewAmount = '';
            _errorMessage = error;
            _rotateKeyOnEdit = true;
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return AlertDialog(
      title: Text(
        _isReviewing ? l10n.reviewTransferTitle : l10n.transfer,
        style: AppTextStyles.sectionTitle,
      ),
      content: ResponsiveDialogContent(
        child: _isReviewing
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.availableBalanceLabel(widget.availableBalance),
                    style: AppTextStyles.bodySecondary,
                  ),
                  const SizedBox(height: 16),
                  Text(l10n.recipientLabel, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(
                    _reviewRecipient,
                    textDirection: TextDirection.ltr,
                    style: AppTextStyles.cardTitle,
                  ),
                  const SizedBox(height: 12),
                  Text(l10n.amountLabel, style: AppTextStyles.caption),
                  const SizedBox(height: 4),
                  Text(
                    _reviewAmount,
                    textDirection: TextDirection.ltr,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.availableBalanceLabel(widget.availableBalance),
                    style: AppTextStyles.bodySecondary,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _accountController,
                    enabled: !_isSubmitting,
                    textInputAction: TextInputAction.next,
                    onChanged: _handleInputChanged,
                    style: AppTextStyles.body,
                    decoration: InputDecoration(
                      labelText: l10n.recipientAccountNumberLabel,
                      hintText: l10n.recipientAccountNumberHint,
                      fillColor: AppColors.background,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _amountController,
                    enabled: !_isSubmitting,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.done,
                    onChanged: _handleInputChanged,
                    onSubmitted: (_) => _handleProceedToReview(),
                    style: AppTextStyles.body,
                    decoration: InputDecoration(
                      labelText: l10n.amountLabel,
                      hintText: l10n.enterAmountHint,
                      fillColor: AppColors.background,
                    ),
                  ),
                  if (_errorMessage != null) ...<Widget>[
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _errorMessage!,
                        style: AppTextStyles.bodySecondary.copyWith(
                          color: AppColors.danger,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting
              ? null
              : (_isReviewing
                    ? _handleBackToEdit
                    : () => Navigator.pop(context)),
          child: Text(
            _isReviewing ? l10n.back : l10n.cancel,
            style: AppTextStyles.bodySecondary,
          ),
        ),
        ElevatedButton(
          onPressed: _isSubmitting
              ? null
              : (_isReviewing
                    ? _handleConfirmTransfer
                    : _handleProceedToReview),
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (_isSubmitting) ...<Widget>[
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  _isReviewing ? l10n.confirmTransfer : l10n.send,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
