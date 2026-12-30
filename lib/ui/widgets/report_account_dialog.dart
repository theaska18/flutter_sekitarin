import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'app_dialog.dart';

/// Ask for a reason and POST an account report. Returns true when sent.
Future<bool> showReportAccountDialog(
  BuildContext context, {
  required int accountId,
  String? accountName,
}) async {
  final reason = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AppDialogTheme(
      child: SimpleDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(UiText.t(dialogContext, 'Laporkan akun')),
      children: [
        for (final entry in <String, String>{
          'spam': UiText.t(dialogContext, 'Spam'),
          'abuse': UiText.t(dialogContext, 'Pelecehan'),
          'fraud': UiText.t(dialogContext, 'Penipuan'),
          'inappropriate': UiText.t(dialogContext, 'Tidak pantas'),
          'other': UiText.t(dialogContext, 'Lainnya'),
        }.entries)
          SimpleDialogOption(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: () => Navigator.of(dialogContext).pop(entry.key),
            child: Text(entry.value),
          ),
      ],
      ),
    ),
  );
  if (reason == null || !context.mounted) return false;
  try {
    await context.read<AuthStore>().api.post('reports', {
      'target_account_id': accountId,
      'category': reason,
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(UiText.t(context, 'Laporan terkirim.'))),
      );
    }
    return true;
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return false;
  }
}
