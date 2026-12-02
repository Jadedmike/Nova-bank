import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/idempotency_key_generator.dart';
import '../../../../l10n/l10n.dart';
import '../../../layout/responsive_content.dart';

/// Financial amount entry dialog used for Deposit (Mock Mode) and Withdraw.
///
/// Owns its [TextEditingController], submission state, inline error state,
/// and per-submission idempotency key lifecycle (reused on retry, rotated on
/// edit after failure).
class AmountDialog extends StatefulWidget {
  final String title;
  final String? availableBalance;
  final Future<String?> Function(String rawAmount, String idempotencyKey)
  onConfirm;

  const AmountDialog({
    super.key,
    required this.title,
    this.availableBalance,
    required this.onConfirm,
  });

  @override
  State<AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<AmountDialog> {
  late final TextEditingController _controller;
  late String _idempotencyKey;
  bool _isSubmitting = false;
  bool _rotateKeyOnEdit = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _controller.dispose();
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

  Future<void> _handleConfirm() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    String? error;
    try {
      error = await widget.onConfirm(_controller.text, _idempotencyKey);
    } finally {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          if (error != null) {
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
      title: Text(widget.title, style: AppTextStyles.sectionTitle),
      content: ResponsiveDialogContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.availableBalance != null) ...<Widget>[
              Text(
                l10n.availableBalanceLabel(widget.availableBalance!),
                style: AppTextStyles.bodySecondary,
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _controller,
              enabled: !_isSubmitting,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textInputAction: TextInputAction.done,
              onChanged: _handleInputChanged,
              onSubmitted: (_) => _handleConfirm(),
              style: AppTextStyles.body,
              decoration: InputDecoration(
                labelText: l10n.amountLabel,
                hintText: l10n.enterAmountHint,
                errorText: _errorMessage,
                errorMaxLines: 3,
                fillColor: AppColors.background,
              ),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel, style: AppTextStyles.bodySecondary),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _handleConfirm,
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
              Flexible(child: Text(l10n.confirm, textAlign: TextAlign.center)),
            ],
          ),
        ),
      ],
    );
  }
}
