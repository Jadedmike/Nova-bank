import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../l10n/l10n.dart';

/// Copies [accountNumber] to the system clipboard and displays a floating
/// [SnackBar] confirming success or reporting failure.
///
/// Trims [accountNumber] and does nothing when the normalized value is empty.
/// Returns `true` when the clipboard write succeeded, or `false` otherwise.
Future<bool> copyAccountNumberToClipboard(
  BuildContext context,
  String accountNumber,
) async {
  final normalized = accountNumber.trim();
  if (normalized.isEmpty) {
    return false;
  }

  final l10n = context.l10n;

  try {
    await Clipboard.setData(ClipboardData(text: normalized));
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.unableToCopyAccountNumber)));
    }
    return false;
  }

  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.accountNumberCopied)));
  }
  return true;
}
