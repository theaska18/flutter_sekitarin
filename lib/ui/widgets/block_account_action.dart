import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../state/social_events.dart';
import '../common.dart';
import 'app_dialog.dart';
import 'fluent/app_dialogs.dart';
import 'fluent/app_messenger.dart';

/// Asks for confirmation before blocking [name].
Future<bool> confirmBlockAccount(BuildContext context, String name) async {
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AppAlertDialog(
      title: Text(UiText.t(dialogContext, 'Blokir akun ini?')),
      content: Text(
        '$name\n${UiText.t(dialogContext, 'Akun ini tidak akan bisa mengirim pesan atau menelepon Anda. Akun personal dan bisnis miliknya ikut diblokir.')}',
      ),
      actions: [
        SizedBox(
          height: 44,
          child: Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
        ),
        SizedBox(
          height: 44,
          child: AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(FluentIcons.blocked, size: 18),
                const SizedBox(width: 6),
                Text(UiText.t(dialogContext, 'Blokir')),
              ],
            ),
          ),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Blocks [accountId] after confirmation. Returns true when the block was
/// created so callers can drop the row/conversation from their list.
Future<bool> blockAccountWithConfirmation(
  BuildContext context,
  int accountId, {
  required String name,
}) async {
  if (!await confirmBlockAccount(context, name)) return false;
  if (!context.mounted) return false;
  try {
    await context.read<AuthStore>().api.post('blocks', {
      'account_id': accountId,
    });
    if (!context.mounted) return false;
    notifyBlockedAccountsChanged();
    showAppToast(context, UiText.t(context, 'Akun diblokir'));
    return true;
  } catch (error) {
    if (context.mounted) showErrorSnack(context, error);
    return false;
  }
}
