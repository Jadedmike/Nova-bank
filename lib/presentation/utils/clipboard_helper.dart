import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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

  try {
    await Clipboard.setData(ClipboardData(text: normalized));
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Unable to copy account number')),
        );
    }
    return false;
  }

  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Account number copied')));
  }
  return true;
}
