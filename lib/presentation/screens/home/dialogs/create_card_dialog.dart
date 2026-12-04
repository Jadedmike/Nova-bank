import 'package:material_ui/material_ui.dart';

import '../../../../core/domain/entities/bank_account.dart';
import '../../../../core/domain/entities/virtual_card.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/idempotency_key_generator.dart';
import '../../../../l10n/l10n.dart';
import '../../../layout/responsive_content.dart';
import '../../../widgets/custom_text_field.dart';

/// Dialog for creating a user-defined custom demonstrative virtual card linked
/// to an active owned [BankAccount].
///
/// Reuses the project's established idempotency lifecycle (same key on retry,
/// rotated on edit after failure) and validates cardholder name against
/// [VirtualCard] domain rules before submission.
class CreateCardDialog extends StatefulWidget {
  final List<BankAccount> activeAccounts;
  final String? initialAccountId;
  final Future<String?> Function({
    required String accountId,
    required String cardholderName,
    required String idempotencyKey,
  })
  onCreate;

  const CreateCardDialog({
    super.key,
    required this.activeAccounts,
    required this.initialAccountId,
    required this.onCreate,
  });

  @override
  State<CreateCardDialog> createState() => _CreateCardDialogState();
}

class _CreateCardDialogState extends State<CreateCardDialog> {
  late final TextEditingController _nameController;
  late String _idempotencyKey;
  String? _selectedAccountId;
  bool _isSubmitting = false;
  bool _rotateKeyOnEdit = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
    _idempotencyKey = IdempotencyKeyGenerator.generate();
    _selectedAccountId =
        widget.initialAccountId ??
        (widget.activeAccounts.isNotEmpty
            ? widget.activeAccounts.first.id
            : null);
  }

  @override
  void didUpdateWidget(covariant CreateCardDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedAccountId == null && widget.activeAccounts.isNotEmpty) {
      _selectedAccountId =
          widget.initialAccountId ?? widget.activeAccounts.first.id;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _handleInputChanged() {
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
    final l10n = context.l10n;
    final accountId = _selectedAccountId;
    if (accountId == null || widget.activeAccounts.isEmpty) {
      setState(() {
        _errorMessage = l10n.noActiveAccountForCard;
      });
      return;
    }

    final normalizedName = VirtualCard.normalizeCardholderName(
      _nameController.text,
    );
    if (!VirtualCard.isValidCardholderName(normalizedName)) {
      setState(() {
        _errorMessage = l10n.errorCardholderNameInvalid;
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    String? error;
    try {
      error = await widget.onCreate(
        accountId: accountId,
        cardholderName: normalizedName,
        idempotencyKey: _idempotencyKey,
      );
    } finally {
      if (mounted) {
        if (error == null) {
          Navigator.of(context).pop(true);
        } else {
          setState(() {
            _isSubmitting = false;
            _rotateKeyOnEdit = true;
            _errorMessage = error;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hasActiveAccounts = widget.activeAccounts.isNotEmpty;

    return AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(l10n.createNewCard, style: AppTextStyles.screenTitle),
      content: ResponsiveDialogContent(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (!hasActiveAccounts)
                Text(
                  l10n.noActiveAccountForCard,
                  style: AppTextStyles.bodySecondary.copyWith(
                    color: AppColors.danger,
                  ),
                )
              else ...<Widget>[
                Text(
                  l10n.cardholderNameLabel,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                CustomTextField(
                  controller: _nameController,
                  hintText: l10n.cardholderNameHint,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => _handleInputChanged(),
                  onSubmitted: (_) => _handleSubmit(),
                ),
                const SizedBox(height: 16),
                Text(
                  l10n.selectAccountLabel,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _selectedAccountId,
                  isExpanded: true,
                  dropdownColor: AppColors.surfaceElevated,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.background,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.border),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                  ),
                  items: widget.activeAccounts
                      .map((account) {
                        return DropdownMenuItem<String>(
                          value: account.id,
                          child: Text(
                            '${account.accountNumber} (${account.balance})',
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyles.body,
                          ),
                        );
                      })
                      .toList(growable: false),
                  onChanged: _isSubmitting
                      ? null
                      : (value) {
                          setState(() {
                            _selectedAccountId = value;
                          });
                          _handleInputChanged();
                        },
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.demoCardDisclaimer,
                  style: AppTextStyles.caption.copyWith(
                    color: AppColors.textMuted,
                  ),
                ),
              ],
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
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
          child: Text(l10n.cancel),
        ),
        ElevatedButton(
          onPressed: (!hasActiveAccounts || _isSubmitting)
              ? null
              : _handleSubmit,
          child: _isSubmitting
              ? Text(l10n.creatingCard)
              : Text(l10n.createNewCard),
        ),
      ],
    );
  }
}
