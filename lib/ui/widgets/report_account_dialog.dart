import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import 'fluent/app_dialogs.dart';
import 'fluent/app_messenger.dart';

/// Ask for a reason and POST an account report. Returns true when sent.
Future<bool> showReportAccountDialog(
  BuildContext context, {
  required int accountId,
  String? accountName,
}) async {
  final reason = await showAppDialog<String>(
    context: context,
    builder: (dialogContext) => AppDialog(
      title: Text(UiText.t(dialogContext, 'Laporkan akun')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in <String, String>{
            'spam': UiText.t(dialogContext, 'Spam'),
            'abuse': UiText.t(dialogContext, 'Pelecehan'),
            'fraud': UiText.t(dialogContext, 'Penipuan'),
            'inappropriate': UiText.t(dialogContext, 'Tidak pantas'),
            'other': UiText.t(dialogContext, 'Lainnya'),
          }.entries)
            ListTile(
              title: Text(entry.value),
              onPressed: () => Navigator.of(dialogContext).pop(entry.key),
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
      showAppToast(context, UiText.t(context, 'Laporan terkirim.'));
    }
    return true;
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return false;
  }
}
