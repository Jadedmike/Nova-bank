import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/idempotency_key_generator.dart';
import '../../../../l10n/l10n.dart';
import '../../../layout/responsive_content.dart';

/// Admin Deposit dialog used in Remote Mode when the current user has admin
/// capability.
///
/// Owns its [TextEditingController]s, submission state, inline error state,
/// and per-submission idempotency key lifecycle.
class AdminDepositDialog extends StatefulWidget {
  final Future<String?> Function(
    String rawTargetAccountNumber,
    String rawAmount,
    String idempotencyKey,
  )
  onSubmit;

  const AdminDepositDialog({super.key, required this.onSubmit});

  @override
  State<AdminDepositDialog> createState() => _AdminDepositDialogState();
}

class _AdminDepositDialogState extends State<AdminDepositDialog> {
  late final TextEditingController _accountNumberController;
  late final TextEditingController _amountController;
  late String _idempotencyKey;
  bool _isSubmitting = false;
  bool _rotateKeyOnEdit = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _accountNumberController = TextEditingController();
    _amountController = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
  }

  @override
  void dispose() {
    _accountNumberController.dispose();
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

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    String? error;
    try {
      error = await widget.onSubmit(
        _accountNumberController.text,
        _amountController.text,
        _idempotencyKey,
      );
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
      title: Text(l10n.adminDeposit, style: AppTextStyles.sectionTitle),
      content: ResponsiveDialogContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            TextField(
              controller: _accountNumberController,
              enabled: !_isSubmitting,
              textInputAction: TextInputAction.next,
              onChanged: _handleInputChanged,
              style: AppTextStyles.body,
              decoration: InputDecoration(
                labelText: l10n.targetAccountNumberLabel,
                hintText: l10n.targetAccountNumberHint,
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
              onSubmitted: (_) => _handleSubmit(),
              style: AppTextStyles.body,
              decoration: InputDecoration(
                labelText: l10n.amountUsdLabel,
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
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          child: Text(l10n.cancel, style: AppTextStyles.bodySecondary),
        ),
        ElevatedButton(
          onPressed: _isSubmitting ? null : _handleSubmit,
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
              Flexible(child: Text(l10n.deposit, textAlign: TextAlign.center)),
            ],
          ),
        ),
      ],
    );
  }
}
